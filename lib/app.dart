import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'i18n/app_lang.dart';

import 'screens/invite_screen.dart';
import 'screens/login_screen.dart';
import 'screens/new_password_screen.dart';
import 'screens/shell/app_shell.dart';
import 'services/backend.dart';
import 'services/device_services.dart';
import 'state/app_scaffold_messenger.dart';
import 'state/app_scope.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/animated_splash.dart';

class TurnosApp extends StatefulWidget {
  const TurnosApp({
    super.key,
    this.backend,
    this.camera,
    this.lang = AppLang.es,
    this.onLangChanged,
  });

  /// null = modo demo con datos en memoria.
  final Backend? backend;
  final PhotoCaptureService? camera;

  /// Idioma al abrir la app y dónde guardar el que se elija.
  final AppLang lang;
  final void Function(AppLang)? onLangChanged;

  @override
  State<TurnosApp> createState() => _TurnosAppState();
}

class _TurnosAppState extends State<TurnosApp> {
  late final AppState _appState = AppState(
    backend: widget.backend,
    camera: widget.camera,
    lang: widget.lang,
    onLangChanged: widget.onLangChanged,
  );

  @override
  void initState() {
    super.initState();
    if (!_appState.isDemo) _appState.restoreSession();
  }

  @override
  void dispose() {
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _appState,
      // El idioma elegido en la app también traduce los componentes de
      // Flutter: reloj, calendario y botones de los diálogos del sistema.
      child: ValueListenableBuilder<AppLang>(
        valueListenable: _appState.langListenable,
        builder: (context, lang, _) => MaterialApp(
          title: 'Turnos',
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: rootScaffoldMessengerKey,
          navigatorKey: rootNavigatorKey,
          theme: AppTheme.light,
          themeMode: ThemeMode.light,
          locale: lang.locale,
          supportedLocales: [for (final l in AppLang.values) l.locale],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const _StartGate(),
        ),
      ),
    );
  }
}

/// Primera pantalla: muestra el splash animado mientras se recupera la
/// sesión y llega la primera carga de datos, y luego decide a dónde ir.
///
/// El splash dura al menos su animación de entrada (~1,5 s) y espera los
/// datos como mucho [_maxDataWait] más, para no retener a nadie si la red
/// va lenta: las pantallas ya saben mostrarse mientras terminan de cargar.
class _StartGate extends StatefulWidget {
  const _StartGate();

  @override
  State<_StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<_StartGate> {
  static const _maxDataWait = Duration(milliseconds: 2500);

  bool _introDone = false;
  bool _dataWaitOver = false;
  Timer? _dataTimer;

  void _onIntroDone() {
    _dataTimer = Timer(_maxDataWait, () {
      if (mounted) setState(() => _dataWaitOver = true);
    });
    setState(() => _introDone = true);
  }

  @override
  void dispose() {
    _dataTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final waitingData = app.isSignedIn && app.loadingData && !_dataWaitOver;
    final showSplash =
        !_introDone ||
        (!app.isDemo &&
            !app.needsNewPassword &&
            (app.restoring || waitingData));

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: .97, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: showSplash
          ? AnimatedSplash(
              key: const ValueKey('splash'),
              tagline: '${app.strings['loginH1']} ${app.strings['loginH2']}',
              onIntroDone: _onIntroDone,
            )
          : KeyedSubtree(key: const ValueKey('app'), child: _destination(app)),
    );
  }

  Widget _destination(AppState app) {
    if (app.isDemo) return const LoginScreen();
    // Enlace de recuperación de contraseña: primero elegir la nueva.
    if (app.needsNewPassword) return const NewPasswordScreen();
    if (!app.isSignedIn) return const LoginScreen();
    if (app.needsInviteAcceptance) return const InviteScreen();
    return const AppShell();
  }
}
