import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/router/route_names.dart';
import '../../../../shared/widgets/romantic_background.dart';
import '../../../../shared/widgets/romantic_glass_card.dart';
import '../../../../shared/widgets/soulsync_button.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  static const int _totalSteps = 3;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      context.go(RouteNames.welcome);
    }
  }

  void _nextPage() {
    if (_currentPage < _totalSteps - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _showPermissionsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.verified_user_rounded, color: ctx.ssPrimary),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('App Permissions'),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'To power real-time couple features, SoulSync may ask for:',
              style: AppTypography.bodySmall.copyWith(color: ctx.ssTextSecondary),
            ),
            const SizedBox(height: 14),
            const _PermissionItem(
              icon: Icons.notifications_active_rounded,
              title: 'Notifications',
              desc: 'Love pulses, chat messages, and safety alerts.',
            ),
            const _PermissionItem(
              icon: Icons.camera_alt_rounded,
              title: 'Camera & Photos',
              desc: 'QR partner pairing and shared memories.',
            ),
            const _PermissionItem(
              icon: Icons.location_on_rounded,
              title: 'Location (Optional)',
              desc: 'SoulSafe distance & live sharing when enabled.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Back'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.go(RouteNames.register);
            },
            child: const Text('Understand & Continue'),
          ),
        ],
      ),
    );
  }

  void _showPartnerCodeDialog(BuildContext context) {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageView(
        controller: _pageController,
        onPageChanged: (i) => setState(() => _currentPage = i),
        children: [
          // Onboarding Screen 1: Preserved original template
          _OnboardingStep1Page(
            onBack: _previousPage,
            onSkip: () => context.go(RouteNames.login),
            onNext: _nextPage,
            totalSteps: _totalSteps,
          ),
          // Onboarding Screen 2: Complete Reference Image 1 ("Private & Safe")
          _OnboardingStep2PrivateSafePage(
            onSkip: () => context.go(RouteNames.login),
            onContinue: _nextPage,
            totalSteps: _totalSteps,
          ),
          // Onboarding Screen 3: Complete Reference Image 2 ("Pair Privately")
          _OnboardingStep3PairPrivatelyPage(
            onBack: _previousPage,
            onSkip: () => context.go(RouteNames.login),
            onGetStarted: () => _showPermissionsDialog(context),
            onEnterPartnerCode: () => _showPartnerCodeDialog(context),
            totalSteps: _totalSteps,
          ),
        ],
      ),
    );
  }
}

/// Preserved Onboarding Screen 1 (untouched layout)
class _OnboardingStep1Page extends StatelessWidget {
  const _OnboardingStep1Page({
    required this.onBack,
    required this.onSkip,
    required this.onNext,
    required this.totalSteps,
  });

  final VoidCallback onBack;
  final VoidCallback onSkip;
  final VoidCallback onNext;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    final isDark = context.ssIsDark;
    return RomanticBackground(
      showFloatingHearts: false,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: onBack,
                    tooltip: 'Back',
                    style: IconButton.styleFrom(
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : AppColors.surfaceVariant,
                    ),
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: context.ssTextPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : AppColors.surfaceVariant,
                      border: Border.all(color: context.ssBorder),
                    ),
                    child: Text(
                      'STEP 1 OF $totalSteps',
                      style: AppTypography.caption.copyWith(
                        color: context.ssTextSecondary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onSkip,
                    child: Text(
                      'Skip',
                      style: AppTypography.labelLarge.copyWith(
                        color: context.ssSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Column(
                  children: [
                    RomanticGlassCard(
                      padding: const EdgeInsets.all(16),
                      borderRadius: 28,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: AspectRatio(
                          aspectRatio: 1.08,
                          child: Image.asset(
                            'assets/images/romantic_couple_hero.jpg',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              color: context.ssSurfaceHigh,
                              child: Icon(
                                Icons.favorite_rounded,
                                size: 72,
                                color: context.ssPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: context.ssPrimary.withValues(alpha: 0.12),
                        border: Border.all(
                          color: context.ssPrimary.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Text(
                        'TWO HEARTS • ONE CONNECTION',
                        style: AppTypography.caption.copyWith(
                          color: context.ssPrimary,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Stay Connected',
                      textAlign: TextAlign.center,
                      style: AppTypography.displayMedium.copyWith(
                        color: context.ssTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Feel close to your partner no matter the distance. Share warm moments, pulses, and daily check-ins effortlessly.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMedium.copyWith(
                        color: context.ssTextSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                children: [
                  _OnboardingDots(activeIndex: 0, total: totalSteps),
                  const SizedBox(height: 20),
                  SoulSyncButton(
                    label: 'Next',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: onNext,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Complete Full-Screen Redesign of Onboarding Screen 2 (Reference Image 1)
class _OnboardingStep2PrivateSafePage extends StatelessWidget {
  const _OnboardingStep2PrivateSafePage({
    required this.onSkip,
    required this.onContinue,
    required this.totalSteps,
  });

  final VoidCallback onSkip;
  final VoidCallback onContinue;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF280B45),
            Color(0xFF20013D),
            Color(0xFF190033),
          ],
        ),
      ),
      child: Stack(
        children: [
          // Ambient radial glow orbs matching Reference Image 1
          Positioned(
            top: -80,
            left: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.secondaryContainerDark.withValues(alpha: 0.28),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            right: -70,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.primaryContainerDark.withValues(alpha: 0.20),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Subtle stardust dots
          const Positioned(top: 72, left: 56, child: _StardustDot(size: 5)),
          const Positioned(top: 195, right: 44, child: _StardustDot(size: 4)),
          const Positioned(bottom: 280, left: 32, child: _StardustDot(size: 7)),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Column(
                children: [
                          // Top Bar: ♡ SoulSync (left) + Skip pill (right)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.favorite_border_rounded,
                                    color: AppColors.primaryContainerDark,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'SoulSync',
                                    style: AppTypography.headlineSmall.copyWith(
                                      color: AppColors.primaryLight,
                                      fontStyle: FontStyle.italic,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              InkWell(
                                onTap: onSkip,
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: AppColors.darkSurfaceHighest.withValues(alpha: 0.45),
                                  ),
                                  child: Text(
                                    'Skip',
                                    style: AppTypography.labelMedium.copyWith(
                                      color: AppColors.darkTextSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Central Glass Vault Sanctuary Card
                          Container(
                            width: double.infinity,
                            constraints: const BoxConstraints(maxWidth: 310),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 22,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(32),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  AppColors.darkSurfaceHigh.withValues(alpha: 0.65),
                                  AppColors.darkSurface.withValues(alpha: 0.48),
                                  AppColors.darkSurfaceLowest.withValues(alpha: 0.80),
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 28,
                                  offset: const Offset(0, 14),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                SizedBox(
                                  width: 196,
                                  height: 164,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Container(
                                        width: 152,
                                        height: 152,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: RadialGradient(
                                            colors: [
                                              AppColors.primaryContainerDark.withValues(alpha: 0.30),
                                              AppColors.secondaryContainerDark.withValues(alpha: 0.16),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                      ),
                                      CustomPaint(
                                        size: const Size(140, 140),
                                        painter: _DashedCirclePainter(
                                          color: AppColors.primaryContainerDark.withValues(alpha: 0.35),
                                        ),
                                      ),
                                      Container(
                                        width: 96,
                                        height: 96,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: const LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              AppColors.primaryContainerDark,
                                              AppColors.darkSurfaceHighest,
                                              AppColors.secondaryContainerDark,
                                            ],
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppColors.primaryContainerDark.withValues(alpha: 0.35),
                                              blurRadius: 22,
                                            ),
                                          ],
                                        ),
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: const [
                                            Icon(
                                              Icons.lock_rounded,
                                              size: 40,
                                              color: AppColors.darkSurfaceLowest,
                                            ),
                                            Positioned(
                                              bottom: 30,
                                              child: Icon(
                                                Icons.favorite_border_rounded,
                                                size: 14,
                                                color: AppColors.primaryLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Positioned(
                                        top: 22,
                                        right: 34,
                                        child: Text(
                                          '✦',
                                          style: TextStyle(
                                            color: AppColors.primaryLight,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      const Positioned(
                                        bottom: 24,
                                        left: 34,
                                        child: Text(
                                          '✧',
                                          style: TextStyle(
                                            color: AppColors.secondaryDark,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      const Positioned(
                                        left: 10,
                                        top: 18,
                                        child: _OrbitalAvatarBadge(
                                          label: 'You',
                                          bgColor: AppColors.secondaryContainerDark,
                                          textColor: AppColors.secondaryDark,
                                        ),
                                      ),
                                      const Positioned(
                                        right: 10,
                                        bottom: 18,
                                        child: _OrbitalAvatarBadge(
                                          label: 'Love',
                                          bgColor: AppColors.primaryContainerDark,
                                          textColor: AppColors.onPrimaryDark,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: AppColors.darkSurfaceLowest.withValues(alpha: 0.68),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.verified_user_outlined,
                                        size: 14,
                                        color: AppColors.primaryLight,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'ZERO KNOWLEDGE VAULT',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.caption.copyWith(
                                            color: AppColors.darkTextPrimary,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.8,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Security Tagline Capsule
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: AppColors.darkSurfaceHigh.withValues(alpha: 0.72),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.shield_outlined,
                                  size: 15,
                                  color: AppColors.primaryLight,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'End-to-End Encrypted Sanctuary',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.labelMedium.copyWith(
                                      color: AppColors.primaryLight,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppColors.primaryLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Editorial Headline: "Private & Safe"
                          RichText(
                            textAlign: TextAlign.center,
                            text: TextSpan(
                              style: AppTypography.displayMedium.copyWith(
                                color: AppColors.darkTextPrimary,
                                fontSize: 30,
                              ),
                              children: [
                                const TextSpan(text: 'Private & '),
                                TextSpan(
                                  text: 'Safe',
                                  style: AppTypography.displayMedium.copyWith(
                                    color: AppColors.primaryLight,
                                    fontStyle: FontStyle.italic,
                                    fontSize: 32,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 295),
                            child: Text(
                              'Your couple space is completely private. Only you two can see what you share, whisper, and remember together.',
                              textAlign: TextAlign.center,
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppColors.darkTextSecondary,
                                height: 1.48,
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Trust Features 2-Column Row
                          const Row(
                            children: [
                              Expanded(
                                child: _TrustPillCard(
                                  icon: Icons.visibility_off_outlined,
                                  iconColor: AppColors.secondaryDark,
                                  title: 'Never Shared',
                                  subtitle: 'No ads, ever',
                                ),
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: _TrustPillCard(
                                  icon: Icons.fingerprint_rounded,
                                  iconColor: AppColors.primaryLight,
                                  title: 'Biometric Lock',
                                  subtitle: 'Passcode & Face ID',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          _OnboardingDots(activeIndex: 1, total: totalSteps),
                          const SizedBox(height: 16),

                          // Radiant Gradient "Continue ->" Button
                          _RadiantGradientPillButton(
                            label: 'Continue',
                            icon: Icons.arrow_forward_rounded,
                            onPressed: onContinue,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.lock_outline_rounded,
                                size: 13,
                                color: AppColors.primaryLight,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '100% Private & Ad-Free Forever',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.darkTextSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Complete Full-Screen Redesign of Onboarding Screen 3 (Reference Image 2)
class _OnboardingStep3PairPrivatelyPage extends StatefulWidget {
  const _OnboardingStep3PairPrivatelyPage({
    required this.onBack,
    required this.onSkip,
    required this.onGetStarted,
    required this.onEnterPartnerCode,
    required this.totalSteps,
  });

  final VoidCallback onBack;
  final VoidCallback onSkip;
  final VoidCallback onGetStarted;
  final VoidCallback onEnterPartnerCode;
  final int totalSteps;

  @override
  State<_OnboardingStep3PairPrivatelyPage> createState() =>
      _OnboardingStep3PairPrivatelyPageState();
}

class _OnboardingStep3PairPrivatelyPageState
    extends State<_OnboardingStep3PairPrivatelyPage> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF2A0C4A),
            Color(0xFF20013D),
            Color(0xFF190033),
          ],
        ),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          child: Column(
            children: [
                      // Top Bar: Back circle + ♡ STEP 3 OF 3 + Skip
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            onPressed: widget.onBack,
                            tooltip: 'Back',
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white.withValues(alpha: 0.06),
                            ),
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 17,
                              color: AppColors.darkTextPrimary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: AppColors.darkSurfaceLow.withValues(alpha: 0.8),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.favorite_border_rounded,
                                  size: 13,
                                  color: AppColors.primaryLight,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'STEP ${widget.totalSteps} OF ${widget.totalSteps}',
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.darkTextPrimary,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: widget.onSkip,
                            child: Text(
                              'Skip',
                              style: AppTypography.labelLarge.copyWith(
                                color: AppColors.darkTextSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Central Sanctuary Card matching Reference Image 2
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxWidth: 330),
                        height: 295,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFF280B45),
                              Color(0xFF190033),
                              Color(0xFF21053B),
                            ],
                          ),
                          border: Border.all(
                            color: AppColors.primaryLight.withValues(alpha: 0.14),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.4),
                              blurRadius: 26,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: const [
                                  Flexible(
                                    child: _FrostedPill(
                                      icon: Icons.circle,
                                      label: 'Sync Live',
                                      iconColor: AppColors.primaryLight,
                                      iconSize: 8,
                                    ),
                                  ),
                                  SizedBox(width: 6),
                                  Flexible(
                                    child: _FrostedPill(
                                      icon: Icons.lock_outline_rounded,
                                      label: 'Private Room',
                                      iconColor: AppColors.primaryLight,
                                    ),
                                  ),
                                ],
                              ),
                              // Center Link Badge + Glowing Infinity Dual-Heart Beacon
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.primaryContainerDark
                                          .withValues(alpha: 0.22),
                                    ),
                                    child: const Icon(
                                      Icons.link_rounded,
                                      color: AppColors.primaryContainerDark,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  SizedBox(
                                    width: 140,
                                    height: 62,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        CustomPaint(
                                          size: const Size(124, 56),
                                          painter: _InfinityBeaconPainter(),
                                        ),
                                        const Positioned(
                                          left: 14,
                                          child: _HeartNode(color: AppColors.primaryLight),
                                        ),
                                        const Positioned(
                                          right: 14,
                                          child: _HeartNode(color: AppColors.secondaryDark),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              // Sync Code Interactive Teaser Capsule
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () {
                                  Clipboard.setData(
                                    const ClipboardData(text: 'LOVE-9241'),
                                  );
                                  setState(() => _copied = true);
                                  Future.delayed(const Duration(seconds: 2), () {
                                    if (mounted) setState(() => _copied = false);
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: AppColors.darkSurfaceLowest.withValues(alpha: 0.85),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.1),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.vpn_key_outlined,
                                        size: 16,
                                        color: AppColors.primaryLight,
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'SYNC CODE',
                                            style: AppTypography.caption.copyWith(
                                              color: AppColors.darkTextSecondary,
                                              fontSize: 9,
                                              letterSpacing: 0.8,
                                            ),
                                          ),
                                          Text(
                                            'LOVE • 9241',
                                            style: AppTypography.labelMedium.copyWith(
                                              color: AppColors.primaryLight,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 1.2,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 16),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(999),
                                          color: AppColors.darkSurfaceHighest,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.copy_rounded,
                                              size: 12,
                                              color: AppColors.darkTextPrimary,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              _copied ? 'Copied!' : 'Copy',
                                              style: AppTypography.caption.copyWith(
                                                color: _copied
                                                    ? AppColors.primaryLight
                                                    : AppColors.darkTextPrimary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Eyebrow Pill: "< TWO HEARTS • ONE CONNECTION"
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: AppColors.darkSurfaceHigh.withValues(alpha: 0.55),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 11,
                              color: AppColors.primaryLight,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'TWO HEARTS • ONE CONNECTION',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.primaryLight,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Editorial Headline: "Pair Privately"
                      Text(
                        'Pair Privately',
                        textAlign: TextAlign.center,
                        style: AppTypography.displayMedium.copyWith(
                          color: const Color(0xFFFFD9E2),
                          fontSize: 30,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 305),
                        child: Text(
                          'Exchange your 8–character invitation code to unlock your private space, daily streaks, and couple games.',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.darkTextSecondary,
                            height: 1.48,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      _OnboardingDots(activeIndex: 2, total: widget.totalSteps),
                      const SizedBox(height: 16),

                      // Primary Gradient CTA: "Get Started ->"
                      _RadiantGradientPillButton(
                        label: 'Get Started',
                        icon: Icons.arrow_forward_rounded,
                        onPressed: widget.onGetStarted,
                      ),
                      const SizedBox(height: 10),

                      // Secondary Frosted Glass Button: "Enter Partner Code"
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: widget.onEnterPartnerCode,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.darkSurface.withValues(alpha: 0.6),
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(
                            Icons.phonelink_ring_rounded,
                            size: 18,
                            color: AppColors.secondaryDark,
                          ),
                          label: Text(
                            'Enter Partner Code',
                            style: AppTypography.labelLarge.copyWith(
                              color: AppColors.darkTextPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.verified_user_rounded,
                            size: 13,
                            color: AppColors.primaryLight,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'End-to-end encrypted • Private couple sanctuary',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption.copyWith(
                                color: AppColors.darkTextSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
        ),
      ),
    );
  }
}

class _OnboardingDots extends StatelessWidget {
  const _OnboardingDots({required this.activeIndex, required this.total});
  final int activeIndex;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        total,
        (i) => AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: activeIndex == i ? 28 : 8,
          height: 8,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient:
                activeIndex == i ? AppColors.luminescentButtonGradient : null,
            color: activeIndex == i
                ? null
                : AppColors.darkTextHint.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}

class _RadiantGradientPillButton extends StatelessWidget {
  const _RadiantGradientPillButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          colors: [
            AppColors.primaryContainerDark,
            AppColors.primaryLight,
            AppColors.secondaryDark,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryContainerDark.withValues(alpha: 0.38),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: AppTypography.titleMedium.copyWith(
                  color: AppColors.onPrimaryDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 19, color: AppColors.onPrimaryDark),
            ],
          ),
        ),
      ),
    );
  }
}

class _StardustDot extends StatelessWidget {
  const _StardustDot({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primaryLight.withValues(alpha: 0.45),
      ),
    );
  }
}

class _TrustPillCard extends StatelessWidget {
  const _TrustPillCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: AppColors.darkSurfaceLow.withValues(alpha: 0.85),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: AppColors.darkSurfaceHigh,
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelMedium.copyWith(
                    color: AppColors.darkTextPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.darkTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FrostedPill extends StatelessWidget {
  const _FrostedPill({
    required this.icon,
    required this.label,
    this.iconColor = AppColors.primaryLight,
    this.iconSize = 13,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: AppColors.darkSurfaceLowest.withValues(alpha: 0.78),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: iconColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                color: AppColors.darkTextPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitalAvatarBadge extends StatelessWidget {
  const _OrbitalAvatarBadge({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  final String label;
  final Color bgColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.darkSurfaceHigh,
        boxShadow: [
          BoxShadow(
            color: bgColor.withValues(alpha: 0.45),
            blurRadius: 12,
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: bgColor),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: textColor,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _HeartNode extends StatelessWidget {
  const _HeartNode({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.darkSurfaceHigh.withValues(alpha: 0.92),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10),
        ],
      ),
      child: Icon(Icons.favorite_border_rounded, size: 15, color: color),
    );
  }
}

class _DashedCirclePainter extends CustomPainter {
  _DashedCirclePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;
    const dashCount = 24;
    const step = (2 * math.pi) / dashCount;
    for (int i = 0; i < dashCount; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * step,
        step * 0.52,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _InfinityBeaconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [
          AppColors.primaryLight,
          AppColors.secondaryDark,
          AppColors.primaryContainerDark,
        ],
      ).createShader(rect)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.28, h * 0.22)
      ..cubicTo(w * 0.05, h * 0.22, w * 0.05, h * 0.78, w * 0.28, h * 0.78)
      ..cubicTo(w * 0.45, h * 0.78, w * 0.55, h * 0.22, w * 0.72, h * 0.22)
      ..cubicTo(w * 0.95, h * 0.22, w * 0.95, h * 0.78, w * 0.72, h * 0.78)
      ..cubicTo(w * 0.55, h * 0.78, w * 0.45, h * 0.22, w * 0.28, h * 0.22);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PermissionItem extends StatelessWidget {
  const _PermissionItem({
    required this.icon,
    required this.title,
    required this.desc,
  });

  final IconData icon;
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: context.ssPrimary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: context.ssPrimary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.titleMedium.copyWith(
                    color: context.ssTextPrimary,
                  ),
                ),
                Text(
                  desc,
                  style: AppTypography.bodySmall.copyWith(
                    color: context.ssTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
