import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../../../core/router/route_names.dart';
import '../providers/auth_provider.dart';

/// Supported social sign-in providers on Android (extensible for future iOS Apple Sign-In).
const List<Map<String, dynamic>> kSocialProviders = [
  {'id': 'google', 'label': 'Google', 'icon': Icons.g_mobiledata_rounded},
];

/// Verified Google Sign-In button (uses genuine Google ID tokens; unverified social providers disabled).
class SocialAuthButtons extends ConsumerStatefulWidget {
  const SocialAuthButtons({super.key});

  @override
  ConsumerState<SocialAuthButtons> createState() => _SocialAuthButtonsState();
}

class _SocialAuthButtonsState extends ConsumerState<SocialAuthButtons> {
  bool _isSigningIn = false;

  Future<void> _handleGoogleSignIn() async {
    if (_isSigningIn) return;
    setState(() => _isSigningIn = true);
    try {
      final user = await ref.read(authRepositoryProvider).signInWithGoogle();
      if (!mounted) return;
      if (!user.profileCompleted) {
        context.go(RouteNames.createProfile);
      } else {
        context.go(RouteNames.home);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiErrorHandler.friendlyMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Divider(color: context.ssBorder)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'OR CONTINUE WITH',
                style: AppTypography.labelMedium.copyWith(
                  color: context.ssTextSecondary,
                  fontSize: 11,
                  letterSpacing: 0.9,
                ),
              ),
            ),
            Expanded(child: Divider(color: context.ssBorder)),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _isSigningIn ? null : _handleGoogleSignIn,
            icon: _isSigningIn
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.g_mobiledata_rounded, size: 26),
            label: Text(
              _isSigningIn ? 'Connecting Google...' : 'Continue with Google',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.ssTextPrimary,
              backgroundColor: context.ssSurface.withValues(alpha: 0.85),
              side: BorderSide(color: context.ssBorder, width: 1.3),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ],
    );
  }
}
