import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:stackfood_multivendor/common/widgets/custom_button_widget.dart';
import 'package:stackfood_multivendor/helper/price_converter.dart';
import 'package:stackfood_multivendor/util/dimensions.dart';
import 'package:stackfood_multivendor/util/styles.dart';

class SavingsCelebrationDialog extends StatefulWidget {
  final double savedAmount;
  const SavingsCelebrationDialog({super.key, required this.savedAmount});

  @override
  State<SavingsCelebrationDialog> createState() => _SavingsCelebrationDialogState();
}

class _SavingsCelebrationDialogState extends State<SavingsCelebrationDialog> with TickerProviderStateMixin {
  late final AnimationController _confettiController;
  late final AnimationController _badgeController;
  late final List<_ConfettiParticle> _particles;

  @override
  void initState() {
    super.initState();
    _confettiController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..forward();

    _badgeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..forward();

    final math.Random rng = math.Random(42);
    const List<Color> palette = [
      Color(0xFF16A34A),
      Color(0xFF20A7DB),
      Color(0xFFF59E0B),
      Color(0xFFEC4899),
      Color(0xFF8B5CF6),
      Color(0xFF10B981),
    ];

    _particles = List<_ConfettiParticle>.generate(34, (int i) {
      final double angle = -math.pi + (rng.nextDouble() * math.pi);
      return _ConfettiParticle(
        startX: 0.5 + (rng.nextDouble() - 0.5) * 0.2,
        startY: 0.28,
        vx: math.cos(angle) * (0.25 + rng.nextDouble() * 0.55),
        vy: -0.45 - rng.nextDouble() * 0.55,
        gravity: 1.05 + rng.nextDouble() * 0.45,
        size: 5 + rng.nextDouble() * 6,
        rotationSpeed: (rng.nextDouble() - 0.5) * 10,
        color: palette[i % palette.length],
        isCircle: i % 3 == 0,
      );
    });
  }

  @override
  void dispose() {
    _confettiController.dispose();
    _badgeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).primaryColor;
    const Color successGreen = Color(0xFF16A34A);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 340,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: CurvedAnimation(
                    parent: _badgeController,
                    curve: Curves.elasticOut,
                  ),
                  child: Container(
                    height: 76,
                    width: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          successGreen.withValues(alpha: 0.2),
                          primary.withValues(alpha: 0.16),
                        ],
                      ),
                      border: Border.all(
                        color: successGreen.withValues(alpha: 0.45),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.celebration_rounded,
                      color: successGreen,
                      size: 38,
                    ),
                  ),
                ),
                const SizedBox(height: Dimensions.paddingLarge),

                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: successGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'INSTANT SAVINGS APPLIED',
                    style: robotoBold.copyWith(
                      fontSize: 11,
                      letterSpacing: 0.6,
                      color: successGreen,
                    ),
                  ),
                ),
                const SizedBox(height: Dimensions.paddingSmall),

                RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: robotoBold.copyWith(
                      fontSize: 22,
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                    ),
                    children: [
                      TextSpan(text: '${'you_save'.tr} '),
                      TextSpan(
                        text: PriceConverter.convertPrice(widget.savedAmount),
                        style: robotoBold.copyWith(
                          fontSize: 24,
                          color: successGreen,
                        ),
                      ),
                      const TextSpan(text: '!'),
                    ],
                  ),
                ),
                const SizedBox(height: Dimensions.paddingExtraSmall),

                Text(
                  'Enjoy extra savings on this order.',
                  textAlign: TextAlign.center,
                  style: robotoRegular.copyWith(
                    fontSize: Dimensions.fontSizeDefault,
                    color: Theme.of(context).hintColor,
                  ),
                ),
                const SizedBox(height: Dimensions.paddingExtraLarge),

                CustomButtonWidget(
                  buttonText: 'Got it',
                  radius: 12,
                  onPressed: () => Get.back(),
                ),
              ],
            ),
          ),

          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _confettiController,
                builder: (BuildContext context, Widget? child) {
                  return CustomPaint(
                    painter: _ConfettiPainter(
                      progress: _confettiController.value,
                      particles: _particles,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiParticle {
  final double startX;
  final double startY;
  final double vx;
  final double vy;
  final double gravity;
  final double size;
  final double rotationSpeed;
  final Color color;
  final bool isCircle;

  const _ConfettiParticle({
    required this.startX,
    required this.startY,
    required this.vx,
    required this.vy,
    required this.gravity,
    required this.size,
    required this.rotationSpeed,
    required this.color,
    required this.isCircle,
  });
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  final List<_ConfettiParticle> particles;

  const _ConfettiPainter({required this.progress, required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final double opacity = progress < 0.7 ? 1.0 : ((1.0 - progress) / 0.3).clamp(0.0, 1.0);

    for (final _ConfettiParticle p in particles) {
      final double dx = (p.startX + p.vx * progress) * size.width;
      final double dy = (p.startY + p.vy * progress + 0.5 * p.gravity * progress * progress) * size.height;

      if (dy < -20 || dy > size.height + 20) continue;

      final Paint paint = Paint()..color = p.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(p.rotationSpeed * progress * math.pi);
      if (p.isCircle) {
        canvas.drawCircle(Offset.zero, p.size * 0.45, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55),
            const Radius.circular(1.5),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => oldDelegate.progress != progress;
}
