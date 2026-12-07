import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'brand_logo.dart';

/// Pantalla de arranque animada. Empieza igual que el splash nativo (logo
/// centrado sobre blanco) para que el paso sea invisible, y en ~1,5 s:
/// el logo hace un pequeño rebote, salen dos ondas verdes, sube un poco y
/// aparece el nombre. Si los datos aún no llegan, quedan tres puntos
/// animados hasta que la app decide entrar.
class AnimatedSplash extends StatefulWidget {
  const AnimatedSplash({super.key, this.tagline = '', this.onIntroDone});

  /// Frase bajo el nombre (en el idioma elegido).
  final String tagline;

  /// Se llama una vez, al terminar la animación de entrada.
  final VoidCallback? onIntroDone;

  /// Duración de la entrada; la puerta de inicio espera al menos esto.
  static const introDuration = Duration(milliseconds: 1500);

  @override
  State<AnimatedSplash> createState() => _AnimatedSplashState();
}

class _AnimatedSplashState extends State<AnimatedSplash>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: AnimatedSplash.introDuration,
  );

  /// Puntos de carga: solo corren cuando la entrada ya terminó.
  late final AnimationController _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool _started = false;
  bool _holdingFirstFrame = false;

  @override
  void initState() {
    super.initState();
    // Mantiene el splash nativo hasta tener el logo en memoria: así no hay
    // un cuadro en blanco ni ondas sin logo mientras se decodifica.
    WidgetsBinding.instance.deferFirstFrame();
    _holdingFirstFrame = true;
  }

  void _releaseFirstFrame() {
    if (!_holdingFirstFrame) return;
    _holdingFirstFrame = false;
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Con "reducir animaciones" la entrada es casi inmediata.
    if (MediaQuery.of(context).disableAnimations) {
      _intro.duration = const Duration(milliseconds: 250);
    }
    precacheImage(BrandLogo.image, context)
        .timeout(const Duration(milliseconds: 3000), onTimeout: () {})
        .whenComplete(() {
          if (!mounted) return;
          _releaseFirstFrame();
          _intro.forward().whenComplete(() {
            if (!mounted) return;
            widget.onIntroDone?.call();
            _dots.repeat();
          });
        });
  }

  @override
  void dispose() {
    _releaseFirstFrame();
    _intro.dispose();
    _dots.dispose();
    super.dispose();
  }

  /// Fracción [begin, end] de la entrada con una curva.
  Animation<double> _part(double begin, double end, Curve curve) =>
      CurvedAnimation(
        parent: _intro,
        curve: Interval(begin, end, curve: curve),
      );

  late final Animation<double> _logoScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 0.86,
      ).chain(CurveTween(curve: Curves.easeInCubic)),
      weight: 15,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.86,
        end: 1.12,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 20,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.12,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 15,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 50),
  ]).animate(_intro);

  late final Animation<double> _lift = _part(.40, .75, Curves.easeInOutCubic);
  late final Animation<double> _ring1 = _part(.18, .78, Curves.easeOutCubic);
  late final Animation<double> _ring2 = _part(.30, .92, Curves.easeOutCubic);
  late final Animation<double> _word = _part(.55, .90, Curves.easeOutCubic);
  late final Animation<double> _tag = _part(.65, .97, Curves.easeOutCubic);
  late final Animation<double> _dotsIn = _part(.85, 1, Curves.easeOut);

  /// Igual que el logo del splash nativo (60 dp), para que el paso no salte.
  static const _logoSize = 60.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: AnimatedBuilder(
          animation: Listenable.merge([_intro, _dots]),
          builder: (context, _) {
            final lift = -28 * _lift.value;
            return SizedBox(
              width: 320,
              height: 360,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  Transform.translate(
                    offset: Offset(0, lift),
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        _Ring(t: _ring1.value, color: AppColors.primary),
                        _Ring(t: _ring2.value, color: AppColors.primaryLight),
                        Transform.scale(
                          scale: _logoScale.value,
                          child: const BrandLogo(height: _logoSize),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 180 + _logoSize / 2 + 26 + lift,
                    child: Column(
                      children: [
                        _Reveal(
                          t: _word.value,
                          child: Text(
                            'Turnos',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                              letterSpacing: -.3,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        _Reveal(
                          t: _tag.value,
                          child: Text(
                            widget.tagline,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.primaryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Opacity(
                          opacity: _dotsIn.value,
                          child: _Dots(t: _dots.value),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Onda que sale del logo y se desvanece. [t] va de 0 a 1.
class _Ring extends StatelessWidget {
  const _Ring({required this.t, required this.color});

  final double t;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (t <= 0 || t >= 1) return const SizedBox.shrink();
    final size = 110 + 170 * t;
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: color.withValues(alpha: .45 * (1 - t)),
            width: 2.5 * (1 - t) + .5,
          ),
        ),
      ),
    );
  }
}

/// Aparece subiendo unos píxeles y con fundido.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.t, required this.child});

  final double t;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
    );
  }
}

/// Tres puntos que saltan en ola.
class _Dots extends StatelessWidget {
  const _Dots({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Builder(
            builder: (context) {
              final phase = (t - i * .16) % 1.0;
              final wave = math.max(0.0, math.sin(phase * math.pi * 2));
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: 8,
                height: 8,
                transform: Matrix4.translationValues(0, -6 * wave, 0),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color.lerp(
                    AppColors.primaryLight,
                    AppColors.primary,
                    wave,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
