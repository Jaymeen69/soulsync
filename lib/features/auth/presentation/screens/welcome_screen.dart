import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/router/route_names.dart';
import '../../../../shared/widgets/soulsync_button.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = context.ssIsDark;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Romantic Couple Hero Image
          Image.asset(
            'assets/images/romantic_couple_hero.jpg',
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.2),
            errorBuilder: (_, __, ___) => Container(
              color: context.ssBg,
            ),
          ),

          // Theme-adaptive atmospheric scrim for crystal-clear legibility
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [
                        const Color(0xFF190033).withValues(alpha: 0.72),
                        const Color(0xFF20013D).withValues(alpha: 0.35),
                        const Color(0xFF20013D).withValues(alpha: 0.88),
                        const Color(0xFF190033).withValues(alpha: 0.98),
                      ]
                    : [
                        const Color(0xFFFAF7FF).withValues(alpha: 0.78),
                        const Color(0xFFFAF7FF).withValues(alpha: 0.20),
                        const Color(0xFFFAF7FF).withValues(alpha: 0.88),
                        const Color(0xFFFAF7FF).withValues(alpha: 0.98),
                      ],
                stops: const [0.0, 0.35, 0.65, 1.0],
              ),
            ),
          ),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                children: [
                  // Top pill badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: isDark
                          ? AppColors.darkSurface.withValues(alpha: 0.65)
                          : Colors.white.withValues(alpha: 0.88),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.16)
                            : AppColors.borderLight,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 14,
                          color: context.ssPrimary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'PRIVATE SANCTUARY FOR TWO',
                          style: AppTypography.caption.copyWith(
                            color: context.ssTextPrimary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(),

                  // Brand Title & Editorial Copy
                  Text(
                    'SoulSync',
                    textAlign: TextAlign.center,
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: 48,
                      color: context.ssTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'TWO HEARTS • ONE CONNECTION • ZERO DISTANCE',
                    textAlign: TextAlign.center,
                    style: AppTypography.labelMedium.copyWith(
                      color: context.ssPrimary,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'A quiet, intimate space created for you and your partner to share pulses, memories, music, and everyday moments.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(
                      color: context.ssTextSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Primary CTA: Begin Our Journey
                  SoulSyncButton(
                    label: 'Begin Our Journey',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: () => context.go(RouteNames.onboarding),
                  ),
                  const SizedBox(height: 12),

                  // Secondary CTA: Existing user Sign In
                  SoulSyncButton(
                    label: 'Already have an account? Sign In',
                    variant: SoulSyncButtonVariant.outlined,
                    onPressed: () => context.go(RouteNames.login),
                  ),
                  const SizedBox(height: 10),

                  // Partner Invitation Entry
                  TextButton.icon(
                    onPressed: () => _showPartnerCodeInfo(context),
                    icon: Icon(
                      Icons.qr_code_2_rounded,
                      size: 18,
                      color: context.ssSecondary,
                    ),
                    label: Text(
                      'Already invited? Enter Partner Code',
                      style: AppTypography.labelMedium.copyWith(
                        color: context.ssSecondary,
                        decoration: TextDecoration.underline,
                        decorationColor: context.ssSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPartnerCodeInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join With a Partner Code'),
        content: Text(
          'Create your account or sign in first, then enter your partner\'s 8-character code or scan their QR code in Quick Connection.',
          style: AppTypography.bodyMedium.copyWith(color: ctx.ssTextSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.go(RouteNames.login);
            },
            child: const Text('Sign In'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.go(RouteNames.register);
            },
            child: const Text('Create Account'),
          ),
        ],
      ),
    );
  }
}
