import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../../../core/router/route_names.dart';
import '../../../../shared/utils/validators.dart';
import '../../../../shared/widgets/romantic_background.dart';
import '../../../../shared/widgets/romantic_glass_card.dart';
import '../../../../shared/widgets/soulsync_button.dart';
import '../../../../shared/widgets/soulsync_text_field.dart';
import '../providers/auth_provider.dart';

class CreateProfileScreen extends ConsumerStatefulWidget {
  const CreateProfileScreen({super.key});

  @override
  ConsumerState<CreateProfileScreen> createState() => _CreateProfileScreenState();
}

class _CreateProfileScreenState extends ConsumerState<CreateProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  bool _initialized = false;
  bool _termsAccepted = false;
  bool _removeAvatar = false;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_termsAccepted) {
      setState(() => _errorMessage = 'Please accept the Terms of Service and Privacy Policy to continue.');
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final user = ref.read(currentUserProvider);
      if (user == null) throw Exception('Not authenticated.');
      await ref.read(authProvider.notifier).completeProfile(
            displayName: _nameCtrl.text.trim(),
            avatarUrl: _removeAvatar ? '' : user.avatarUrl,
            termsAccepted: _termsAccepted,
          );
      if (mounted) context.go(RouteNames.home);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = ApiErrorHandler.friendlyMessage(e));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (!_initialized && user != null) {
      _initialized = true;
      if (user.displayName.isNotEmpty) {
        _nameCtrl.text = user.displayName;
      }
    }

    final avatarUrl = (!_removeAvatar && (user?.avatarUrl?.isNotEmpty ?? false))
        ? user!.avatarUrl
        : null;

    return Scaffold(
      body: RomanticBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      Text(
                        'Complete Your Profile',
                        style: AppTypography.displayMedium.copyWith(color: context.ssTextPrimary),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Review your details before entering your private SoulSync space.',
                        style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary),
                      ),
                      const SizedBox(height: 24),
                      RomanticGlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 48,
                              backgroundColor: context.ssSurfaceVariant,
                              backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                              child: avatarUrl == null
                                  ? Icon(Icons.person_rounded, size: 52, color: context.ssPrimary)
                                  : null,
                            ),
                            if (user?.avatarUrl?.isNotEmpty ?? false) ...[
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: () => setState(() => _removeAvatar = !_removeAvatar),
                                child: Text(_removeAvatar ? 'Restore Google Photo' : 'Skip Photo (Use Initials)'),
                              ),
                            ],
                            const SizedBox(height: 16),
                            if (_errorMessage != null) ...[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                margin: const EdgeInsets.only(bottom: 14),
                                decoration: BoxDecoration(
                                  color: AppColors.error.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(_errorMessage!, style: TextStyle(color: AppColors.error, fontSize: 13)),
                              ),
                            ],
                            SoulSyncTextField(
                              label: 'Full Name',
                              hint: 'What should your partner call you?',
                              controller: _nameCtrl,
                              prefixIcon: Icons.person_outline_rounded,
                              validator: Validators.displayName,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _save(),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              initialValue: user?.email ?? '',
                              readOnly: true,
                              enabled: false,
                              decoration: InputDecoration(
                                labelText: 'Verified Google Email',
                                prefixIcon: const Icon(Icons.verified_user_outlined),
                                filled: true,
                                fillColor: context.ssInputFill,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 14),
                            CheckboxListTile(
                              value: _termsAccepted,
                              onChanged: (v) => setState(() => _termsAccepted = v ?? false),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                'I accept the Terms of Service and Privacy Policy.',
                                style: AppTypography.bodySmall.copyWith(color: context.ssTextPrimary),
                              ),
                            ),
                            const SizedBox(height: 18),
                            SoulSyncButton(
                              label: 'Continue',
                              icon: Icons.arrow_forward_rounded,
                              onPressed: _save,
                              isLoading: _isLoading,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
