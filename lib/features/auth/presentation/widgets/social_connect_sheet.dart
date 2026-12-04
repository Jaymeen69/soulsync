import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../../../core/router/route_names.dart';
import '../providers/auth_provider.dart';

/// Supported non-authenticating social profile link providers.
const List<Map<String, dynamic>> kSocialProviders = [
  {'id': 'google', 'label': 'Google', 'icon': Icons.g_mobiledata_rounded},
  {'id': 'apple', 'label': 'Apple', 'icon': Icons.apple_rounded},
  {'id': 'instagram', 'label': 'Instagram', 'icon': Icons.camera_alt_outlined},
  {'id': 'facebook', 'label': 'Facebook', 'icon': Icons.facebook_rounded},
  {'id': 'other', 'label': 'Other', 'icon': Icons.public_rounded},
];

/// Developer-only dialog to inspect or override backend URL in debug builds.
Future<void> showServerUrlDialog(BuildContext context) async {
  if (!kDebugMode || ApiConfig.isProduction) return;
  final ctrl = TextEditingController(text: AuthNotifier.apiBaseUrl);
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: context.ssSurface,
      title: Text(
        'Server Connection (Dev)',
        style: TextStyle(color: context.ssTextPrimary, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Enter a custom development or staging backend URL.',
            style: TextStyle(color: context.ssTextSecondary, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            style: TextStyle(color: context.ssTextPrimary, fontSize: 13.5),
            decoration: InputDecoration(
              labelText: 'Backend API URL',
              hintText: ApiConfig.defaultDevUrl,
              filled: true,
              fillColor: context.ssInputFill,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await AuthNotifier.setServerUrl('');
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Reset Default'),
        ),
        ElevatedButton(
          onPressed: () async {
            await AuthNotifier.setServerUrl(ctrl.text);
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
  ctrl.dispose();
}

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
      await ref.read(authRepositoryProvider).signInWithGoogle();
      if (mounted) context.go(RouteNames.home);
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
