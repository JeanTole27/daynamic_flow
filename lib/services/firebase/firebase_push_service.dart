import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../config/env.dart';
import '../push_service.dart';

/// Canal de Android para todos los avisos. Debe coincidir con CHANNEL_ID
/// en `supabase/functions/send-push`.
const pushChannelId = 'turnos_default';

/// Ícono monocromo de la barra de estado (res/drawable/ic_stat_notify.xml).
const _androidIcon = 'ic_stat_notify';

/// Push con Firebase Cloud Messaging.
///
/// Usa el token de registro de FCM (getToken). firebase_messaging 17 lo
/// marca obsoleto a favor de register()/FID, pero sigue funcionando y es lo
/// que acepta `send-push` (API HTTP v1, campo `token`). Migrar a FID implica
/// cambiar también la Edge Function. Con la app cerrada o en segundo plano
/// el sistema muestra la notificación solo; con la app abierta se muestra
/// con `flutter_local_notifications`.
class FirebasePushService implements PushService {
  FirebasePushService._();

  final _messaging = FirebaseMessaging.instance;
  final _local = FlutterLocalNotificationsPlugin();

  // Una sola suscripción (AppState) y guarda lo que llegue antes, como el
  // toque que abrió la app.
  final _taps = StreamController<PushTap>();

  bool Function(Map<String, dynamic> data) _showInForeground = (_) => true;

  int _localId = 0;
  String _channelName = pushChannelId;

  /// Configuración de Firebase desde `env.json`, o null si falta.
  static FirebaseOptions? get options {
    if (Env.firebaseProjectId.isEmpty || Env.firebaseSenderId.isEmpty) {
      return null;
    }
    if (Platform.isAndroid &&
        Env.firebaseAndroidApiKey.isNotEmpty &&
        Env.firebaseAndroidAppId.isNotEmpty) {
      return const FirebaseOptions(
        apiKey: Env.firebaseAndroidApiKey,
        appId: Env.firebaseAndroidAppId,
        messagingSenderId: Env.firebaseSenderId,
        projectId: Env.firebaseProjectId,
      );
    }
    if (Platform.isIOS &&
        Env.firebaseIosApiKey.isNotEmpty &&
        Env.firebaseIosAppId.isNotEmpty) {
      return const FirebaseOptions(
        apiKey: Env.firebaseIosApiKey,
        appId: Env.firebaseIosAppId,
        messagingSenderId: Env.firebaseSenderId,
        projectId: Env.firebaseProjectId,
        iosBundleId: Env.firebaseIosBundleId,
      );
    }
    return null;
  }

  /// Inicializa Firebase y las notificaciones locales. Devuelve null (sin
  /// push, la app sigue igual) si no hay configuración o algo falla.
  static Future<FirebasePushService?> create({
    required String channelName,
  }) async {
    final opts = options;
    if (opts == null) return null;
    try {
      await Firebase.initializeApp(options: opts);
      final service = FirebasePushService._();
      await service._init(channelName);
      return service;
    } on Object {
      return null;
    }
  }

  Future<void> _init(String channelName) async {
    _channelName = channelName;
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_androidIcon),
        // El permiso lo pide FirebaseMessaging en enable().
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _onLocalTap(r.payload),
    );
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          AndroidNotificationChannel(
            pushChannelId,
            channelName,
            importance: Importance.high,
          ),
        );

    // En iOS no mostrar el banner nativo con la app abierta: lo muestra
    // _onForeground, que puede filtrar (p. ej. el chat que ya está abierto).
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: false,
    );

    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(
      (m) => _taps.add(PushTap.fromData(m.data)),
    );
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _taps.add(PushTap.fromData(initial.data));
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _onLocalTap(launch!.notificationResponse?.payload);
    }
  }

  void _onLocalTap(String? payload) {
    if (payload == null) return;
    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      _taps.add(PushTap.fromData(data));
    } on Object {
      // Payload ajeno: ignorar.
    }
  }

  Future<void> _onForeground(RemoteMessage m) async {
    final n = m.notification;
    if (n == null || !_showInForeground(m.data)) return;
    await _local.show(
      id: _localId++,
      title: n.title,
      body: n.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          pushChannelId,
          _channelName,
          icon: _androidIcon,
          importance: Importance.high,
          priority: Priority.high,
          tag: m.data['thread_id'] as String?,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentSound: true,
        ),
      ),
      payload: jsonEncode(m.data),
    );
  }

  @override
  String get platform => Platform.isIOS ? 'ios' : 'android';

  @override
  Future<String?> enable() async {
    final settings = await _messaging.requestPermission();
    final status = settings.authorizationStatus;
    if (status != AuthorizationStatus.authorized &&
        status != AuthorizationStatus.provisional) {
      return null;
    }
    if (Platform.isIOS) {
      // En iOS el token de FCM necesita antes el de APNs, que tarda un poco.
      for (var i = 0; i < 10; i++) {
        if (await _messaging.getAPNSToken() != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    // ignore: deprecated_member_use
    return _messaging.getToken();
  }

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRefresh => _messaging.onTokenRefresh;

  @override
  // ignore: deprecated_member_use
  Future<void> disable() => _messaging.deleteToken();

  @override
  Stream<PushTap> get taps => _taps.stream;

  @override
  set shouldShowInForeground(bool Function(Map<String, dynamic> data) test) =>
      _showInForeground = test;
}
