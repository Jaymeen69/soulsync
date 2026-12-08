import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../../../core/router/route_names.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../shared/utils/validators.dart';
import '../../../../shared/widgets/soulsync_text_field.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'help_support_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  // Notification Preferences (backed by PostgreSQL)
  bool _notifChat = true;
  bool _notifVoice = true;
  bool _notifCalls = true;
  bool _notifPulses = true;
  bool _notifMood = true;
  bool _notifQuestions = true;
  bool _notifGifts = true;
  bool _notifLetters = true;
  bool _notifReunion = true;
  bool _notifSafety = true;
  bool _notifSound = true;
  bool _notifVibration = true;
  bool _notifQuietHours = false;

  // Privacy Preferences (backed by PostgreSQL)
  bool _showOnlineStatus = true;
  bool _showLastSeen = true;
  bool _readReceipts = true;
  bool _shareMood = true;
  bool _shareLocation = true;
  bool _hideNotifPreview = false;

  @override
  void initState() {
    super.initState();
    _loadBackendPreferences();
  }

  Future<void> _loadBackendPreferences() async {
    try {
      final prefs = await ref.read(authRepositoryProvider).fetchPreferences();
      final priv = prefs['privacy'] as Map<String, dynamic>? ?? {};
      final notif = prefs['notifications'] as Map<String, dynamic>? ?? {};
      if (!mounted) return;
      setState(() {
        _showOnlineStatus = priv['show_online_status'] as bool? ?? true;
        _showLastSeen = priv['show_last_seen'] as bool? ?? true;
        _readReceipts = priv['read_receipts'] as bool? ?? true;
        _shareMood = priv['share_mood'] as bool? ?? true;
        _shareLocation = priv['share_location'] as bool? ?? true;
        _hideNotifPreview = priv['hide_notification_preview'] as bool? ?? false;

        _notifChat = notif['chat'] as bool? ?? true;
        _notifVoice = notif['voice_messages'] as bool? ?? true;
        _notifCalls = notif['calls'] as bool? ?? true;
        _notifPulses = notif['love_pulse'] as bool? ?? true;
        _notifMood = notif['mood_sync'] as bool? ?? true;
        _notifQuestions = notif['daily_questions'] as bool? ?? true;
        _notifGifts = notif['gifts'] as bool? ?? true;
        _notifLetters = notif['letters'] as bool? ?? true;
        _notifReunion = notif['reunion_anniversary'] as bool? ?? true;
        _notifSafety = notif['safety_alerts'] as bool? ?? true;
        _notifSound = notif['sound'] as bool? ?? true;
        _notifVibration = notif['vibration'] as bool? ?? true;
        _notifQuietHours = notif['quiet_hours_enabled'] as bool? ?? false;
      });
    } catch (_) {}
  }

  final List<String> _avatars = [
    'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=200',
    'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=200',
    'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=200',
    'https://images.unsplash.com/photo-1539571696357-5a69c17a67c6?w=200',
    'https://images.unsplash.com/photo-1524504388940-b1c1722653e1?w=200',
  ];

  void _showAvatarPicker(SoulSyncUser user) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.ssSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Choose Your Profile Picture ✨', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ctx.ssTextPrimary)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: _avatars.map((url) {
                return InkWell(
                  onTap: () async {
                    Navigator.pop(ctx);
                    await http.post(
                      Uri.parse('${AuthNotifier.apiBaseUrl}/api/account/update-profile'),
                      headers: {'Content-Type': 'application/json'},
                      body: jsonEncode({'user_id': user.id, 'avatar_url': url}),
                    );
                    ref.read(authRepositoryProvider).updateProfile(avatarUrl: url);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✨ Profile picture updated!')));
                  },
                  child: CircleAvatar(
                    radius: 32,
                    backgroundImage: NetworkImage(url),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  void _showEditProfileDialog(SoulSyncUser user) {
    final nameCtrl = TextEditingController(text: user.displayName);
    final partnerCtrl = TextEditingController(text: user.partnerName ?? '');
    final bioCtrl = TextEditingController(text: '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Edit Profile 👤', style: TextStyle(fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                style: TextStyle(color: ctx.ssTextPrimary),
                decoration: InputDecoration(
                  labelText: 'Your Name',
                  filled: true,
                  fillColor: ctx.ssInputFill,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: ctx.ssBorder)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: partnerCtrl,
                style: TextStyle(color: ctx.ssTextPrimary),
                decoration: InputDecoration(
                  labelText: 'Partner Nickname',
                  filled: true,
                  fillColor: ctx.ssInputFill,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: ctx.ssBorder)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bioCtrl,
                style: TextStyle(color: ctx.ssTextPrimary),
                decoration: InputDecoration(
                  labelText: 'Love Bio / Status',
                  filled: true,
                  fillColor: ctx.ssInputFill,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: ctx.ssBorder)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            onPressed: () async {
              final newName = nameCtrl.text.trim();
              final newPartner = partnerCtrl.text.trim();
              if (newName.isEmpty) return;
              Navigator.pop(ctx);
              await http.post(
                Uri.parse('${AuthNotifier.apiBaseUrl}/api/account/update-profile'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'user_id': user.id,
                  'name': newName,
                  'partner_nickname': newPartner,
                  'bio': bioCtrl.text.trim(),
                }),
              );
              await ref.read(authRepositoryProvider).updateProfile(
                    displayName: newName,
                    partnerName: newPartner.isNotEmpty ? newPartner : user.partnerName,
                  );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('✨ Profile updated successfully!')),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showSocialAccountsDialog(SoulSyncUser user) {
    final accountCtrl = TextEditingController();
    String selectedProvider = 'google';
    bool isSaving = false;
    String? dlgError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final currentUser = ref.read(currentUserProvider) ?? user;
          final linked = currentUser.socialAccounts;
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Connected Social Accounts 🔗', style: TextStyle(fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (dlgError != null) ...[
                    Text(dlgError!, style: const TextStyle(color: AppColors.error, fontSize: 12)),
                    const SizedBox(height: 8),
                  ],
                  if (linked.isEmpty && (currentUser.socialAccount == null || currentUser.socialAccount!.isEmpty))
                    const Text('No social accounts linked yet.', style: TextStyle(fontSize: 13))
                  else ...[
                    ...linked.map((a) {
                      final prov = (a['provider'] ?? 'social').toString();
                      final acc = (a['account'] ?? '').toString();
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.link_rounded, color: AppColors.primary),
                        title: Text(prov[0].toUpperCase() + prov.substring(1), style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(acc, style: const TextStyle(fontSize: 12)),
                        trailing: IconButton(
                          icon: const Icon(Icons.link_off_rounded, color: AppColors.error, size: 19),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  setDlgState(() => isSaving = true);
                                  try {
                                    await ref.read(authRepositoryProvider).updateSocialAccount(
                                          action: 'disconnect',
                                          provider: prov,
                                        );
                                    setDlgState(() => isSaving = false);
                                  } catch (e) {
                                    setDlgState(() {
                                      isSaving = false;
                                      dlgError = e.toString().replaceFirst('Exception: ', '');
                                    });
                                  }
                                },
                        ),
                      );
                    }),
                  ],
                  const Divider(height: 20),
                  DropdownButtonFormField<String>(
                    value: selectedProvider,
                    decoration: const InputDecoration(labelText: 'Provider', isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'google', child: Text('Google')),
                    ],
                    onChanged: (v) => setDlgState(() => selectedProvider = v ?? 'google'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: accountCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Account Email or Handle',
                      hintText: 'name@gmail.com or @username',
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
              ElevatedButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        if (accountCtrl.text.trim().isEmpty) {
                          setDlgState(() => dlgError = 'Please enter your social email or handle.');
                          return;
                        }
                        setDlgState(() {
                          isSaving = true;
                          dlgError = null;
                        });
                        try {
                          await ref.read(authRepositoryProvider).updateSocialAccount(
                                action: 'connect',
                                provider: selectedProvider,
                                account: accountCtrl.text.trim(),
                              );
                          accountCtrl.clear();
                          setDlgState(() => isSaving = false);
                        } catch (e) {
                          setDlgState(() {
                            isSaving = false;
                            dlgError = e.toString().replaceFirst('Exception: ', '');
                          });
                        }
                      },
                child: Text(isSaving ? 'Saving...' : 'Connect'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showChangeEmailDialog(SoulSyncUser user) {
    final emailCtrl = TextEditingController();
    final otpCtrl = TextEditingController();
    bool otpSent = false;
    bool isSubmitting = false;
    String? dlgError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Change Email ✉️', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (dlgError != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(dlgError!, style: const TextStyle(color: AppColors.error, fontSize: 12)),
                ),
              ],
              if (!otpSent) ...[
                Text('Enter your new email address. We will email a 6-digit verification code (valid 5 min).', style: TextStyle(fontSize: 12, color: context.ssTextSecondary)),
                const SizedBox(height: 14),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(color: context.ssTextPrimary),
                  decoration: InputDecoration(
                    labelText: 'New Email',
                    filled: true,
                    fillColor: context.ssInputFill,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.ssBorder)),
                  ),
                ),
              ] else ...[
                Text('Verification code sent to ${emailCtrl.text.trim()}. Enter the 6-digit OTP below:', style: TextStyle(fontSize: 12, color: context.ssTextSecondary)),
                const SizedBox(height: 14),
                TextField(
                  controller: otpCtrl,
                  maxLength: 6,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: context.ssTextPrimary),
                  decoration: InputDecoration(
                    labelText: '6-digit OTP',
                    filled: true,
                    fillColor: context.ssInputFill,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.ssBorder)),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: isSubmitting ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final newEmail = emailCtrl.text.trim().toLowerCase();
                      if (!otpSent) {
                        if (newEmail.isEmpty || !newEmail.contains('@')) {
                          setDlgState(() => dlgError = 'Please enter a valid email address.');
                          return;
                        }
                        setDlgState(() {
                          isSubmitting = true;
                          dlgError = null;
                        });
                        try {
                          await ref.read(authRepositoryProvider).requestChangeEmail(newEmail);
                          setDlgState(() {
                            otpSent = true;
                            isSubmitting = false;
                          });
                        } catch (e) {
                          setDlgState(() {
                            isSubmitting = false;
                            dlgError = e.toString().replaceFirst('Exception: ', '');
                          });
                        }
                      } else {
                        final code = otpCtrl.text.trim();
                        if (code.length < 6) {
                          setDlgState(() => dlgError = 'Enter the 6-digit OTP.');
                          return;
                        }
                        setDlgState(() {
                          isSubmitting = true;
                          dlgError = null;
                        });
                        try {
                          await ref.read(authRepositoryProvider).verifyChangeEmail(
                                newEmail: newEmail,
                                otp: code,
                              );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text('✨ Email changed to $newEmail and verified!')),
                            );
                          }
                        } catch (e) {
                          setDlgState(() {
                            isSubmitting = false;
                            dlgError = e.toString().replaceFirst('Exception: ', '');
                          });
                        }
                      }
                    },
              child: Text(isSubmitting ? 'Please wait...' : (otpSent ? 'Verify & Change' : 'Send Code')),
            ),
          ],
        ),
      ),
    );
  }

  void _showChangePasswordDialog(SoulSyncUser user) {
    final currentPwCtrl = TextEditingController();
    final newPwCtrl = TextEditingController();
    final confirmPwCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Change Password 🔒', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SoulSyncTextField(
                  controller: currentPwCtrl,
                  label: 'Current Password',
                  obscureText: true,
                  prefixIcon: Icons.lock_clock_rounded,
                ),
                const SizedBox(height: 12),
                SoulSyncTextField(
                  controller: newPwCtrl,
                  label: 'New Password',
                  obscureText: true,
                  validator: Validators.password,
                  prefixIcon: Icons.lock_outline_rounded,
                ),
                const SizedBox(height: 12),
                SoulSyncTextField(
                  controller: confirmPwCtrl,
                  label: 'Confirm New Password',
                  obscureText: true,
                  validator: (v) => Validators.confirmPassword(v, newPwCtrl.text),
                  prefixIcon: Icons.lock_reset_rounded,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(authRepositoryProvider).changePassword(
                      oldPassword: currentPwCtrl.text,
                      newPassword: newPwCtrl.text,
                    );
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Password changed successfully! Other sessions signed out.')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(ApiErrorHandler.friendlyMessage(e))),
                  );
                }
              }
            },
            child: const Text('Update Password'),
          ),
        ],
      ),
    );
  }

  void _showNotificationPreferencesDialog() {
    bool isSaving = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Notification Preferences 🔔', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(title: const Text('Couple Chat Messages', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifChat, onChanged: (v) => setDlgState(() => _notifChat = v)),
                SwitchListTile(title: const Text('Voice Messages', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifVoice, onChanged: (v) => setDlgState(() => _notifVoice = v)),
                SwitchListTile(title: const Text('Voice & Video Calls', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifCalls, onChanged: (v) => setDlgState(() => _notifCalls = v)),
                SwitchListTile(title: const Text('Love Pulses', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifPulses, onChanged: (v) => setDlgState(() => _notifPulses = v)),
                SwitchListTile(title: const Text('Mood Sync Updates', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifMood, onChanged: (v) => setDlgState(() => _notifMood = v)),
                SwitchListTile(title: const Text('Daily Questions', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifQuestions, onChanged: (v) => setDlgState(() => _notifQuestions = v)),
                SwitchListTile(title: const Text('Gifts & Surprises', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifGifts, onChanged: (v) => setDlgState(() => _notifGifts = v)),
                SwitchListTile(title: const Text('Love Letters & Schedules', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifLetters, onChanged: (v) => setDlgState(() => _notifLetters = v)),
                SwitchListTile(title: const Text('Reunion & Anniversary Reminders', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifReunion, onChanged: (v) => setDlgState(() => _notifReunion = v)),
                SwitchListTile(title: const Text('Safety & Speed Alerts (Non-SOS)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifSafety, onChanged: (v) => setDlgState(() => _notifSafety = v)),
                const Divider(),
                SwitchListTile(title: const Text('Notification Sound', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifSound, onChanged: (v) => setDlgState(() => _notifSound = v)),
                SwitchListTile(title: const Text('Vibration', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), value: _notifVibration, onChanged: (v) => setDlgState(() => _notifVibration = v)),
                SwitchListTile(title: const Text('Quiet Hours (11 PM – 7 AM UTC)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), subtitle: const Text('Emergency SOS alerts bypass quiet hours', style: TextStyle(fontSize: 11)), value: _notifQuietHours, onChanged: (v) => setDlgState(() => _notifQuietHours = v)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: isSaving
                  ? null
                  : () async {
                      setDlgState(() => isSaving = true);
                      try {
                        await ref.read(authRepositoryProvider).savePreferences(notifications: {
                              'chat': _notifChat,
                              'voice_messages': _notifVoice,
                              'calls': _notifCalls,
                              'love_pulse': _notifPulses,
                              'mood_sync': _notifMood,
                              'daily_questions': _notifQuestions,
                              'gifts': _notifGifts,
                              'letters': _notifLetters,
                              'reunion_anniversary': _notifReunion,
                              'safety_alerts': _notifSafety,
                              'sound': _notifSound,
                              'vibration': _notifVibration,
                              'quiet_hours_enabled': _notifQuietHours,
                            });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notification preferences saved to your account!')));
                        }
                      } catch (e) {
                        setDlgState(() => isSaving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ApiErrorHandler.friendlyMessage(e))));
                        }
                      }
                    },
              child: Text(isSaving ? 'Saving...' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _showPrivacyPreferencesDialog() {
    bool isSaving = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Privacy & Visibility 🛡️', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(title: const Text('Online Status Visibility', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), subtitle: const Text('Let partner see when you are active', style: TextStyle(fontSize: 11)), value: _showOnlineStatus, onChanged: (v) => setDlgState(() => _showOnlineStatus = v)),
                SwitchListTile(title: const Text('Last Seen Visibility', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), subtitle: const Text('Share last active timestamp with partner', style: TextStyle(fontSize: 11)), value: _showLastSeen, onChanged: (v) => setDlgState(() => _showLastSeen = v)),
                SwitchListTile(title: const Text('Message Read Receipts', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), subtitle: const Text('Double checkmarks when read', style: TextStyle(fontSize: 11)), value: _readReceipts, onChanged: (v) => setDlgState(() => _readReceipts = v)),
                SwitchListTile(title: const Text('Share Mood with Partner', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), subtitle: const Text('Allow partner to see non-private moods', style: TextStyle(fontSize: 11)), value: _shareMood, onChanged: (v) => setDlgState(() => _shareMood = v)),
                SwitchListTile(title: const Text('Allow Location Sharing', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), subtitle: const Text('Consent for SoulSafe location features', style: TextStyle(fontSize: 11)), value: _shareLocation, onChanged: (v) => setDlgState(() => _shareLocation = v)),
                SwitchListTile(title: const Text('Hide Notification Previews', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)), subtitle: const Text('Mask private message content on lock screen', style: TextStyle(fontSize: 11)), value: _hideNotifPreview, onChanged: (v) => setDlgState(() => _hideNotifPreview = v)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: isSaving
                  ? null
                  : () async {
                      setDlgState(() => isSaving = true);
                      try {
                        await ref.read(authRepositoryProvider).savePreferences(privacy: {
                              'show_online_status': _showOnlineStatus,
                              'show_last_seen': _showLastSeen,
                              'read_receipts': _readReceipts,
                              'share_mood': _shareMood,
                              'share_location': _shareLocation,
                              'hide_notification_preview': _hideNotifPreview,
                            });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Privacy settings saved and enforced!')));
                        }
                      } catch (e) {
                        setDlgState(() => isSaving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ApiErrorHandler.friendlyMessage(e))));
                        }
                      }
                    },
              child: Text(isSaving ? 'Saving...' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _showActiveSessionsDialog(SoulSyncUser user) async {
    List<Map<String, dynamic>> sessions = [];
    String? loadErr;
    bool loading = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          if (loading && sessions.isEmpty && loadErr == null) {
            ref.read(authRepositoryProvider).fetchActiveSessions().then((list) {
              if (ctx.mounted) {
                setDlgState(() {
                  sessions = list;
                  loading = false;
                });
              }
            }).catchError((e) {
              if (ctx.mounted) {
                setDlgState(() {
                  loadErr = ApiErrorHandler.friendlyMessage(e);
                  loading = false;
                });
              }
            });
          }
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Active Sessions 📱', style: TextStyle(fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 340,
              child: loading
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : loadErr != null
                      ? Text(loadErr!, style: const TextStyle(color: AppColors.error, fontSize: 13))
                      : sessions.isEmpty
                          ? const Text('No active sessions found.', style: TextStyle(fontSize: 13))
                          : SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: sessions.map((s) {
                                  final isCurrent = s['is_current'] == true;
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      isCurrent ? Icons.phone_android_rounded : Icons.devices_other_rounded,
                                      color: isCurrent ? AppColors.success : ctx.ssTextSecondary,
                                    ),
                                    title: Text(
                                      '${s['device'] ?? 'SoulSync Device'}${isCurrent ? ' (Current)' : ''}',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(
                                      'IP: ${s['ip'] ?? 'unknown'} • ${s['last_seen'] ?? s['created_at'] ?? ''}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
                onPressed: sessions.isEmpty
                    ? null
                    : () async {
                        try {
                          final cnt = await ref.read(authRepositoryProvider).revokeOtherSessions();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Signed out $cnt other active session(s).')),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(ApiErrorHandler.friendlyMessage(e))),
                            );
                          }
                        }
                      },
                child: const Text('Sign Out Other Devices'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDownloadDataDialog(SoulSyncUser user) async {
    bool isExporting = false;
    String? exportResultMsg;
    String? exportErr;
    String? exportJson;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Download Personal Data 📦', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Export all your personal profile data, pulses, moods, memories, and love letters in portable JSON format.',
                style: TextStyle(fontSize: 13, color: ctx.ssTextSecondary),
              ),
              if (exportErr != null) ...[
                const SizedBox(height: 10),
                Text(exportErr!, style: const TextStyle(color: AppColors.error, fontSize: 12.5)),
              ],
              if (exportResultMsg != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(exportResultMsg!, style: const TextStyle(color: AppColors.success, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            if (exportJson != null)
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: exportJson!));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Export JSON copied to clipboard!')));
                  }
                },
                child: const Text('Copy JSON'),
              ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: isExporting
                  ? null
                  : () async {
                      setDlgState(() {
                        isExporting = true;
                        exportErr = null;
                      });
                      try {
                        final data = await ref.read(authRepositoryProvider).exportPersonalData();
                        final pretty = const JsonEncoder.withIndent('  ').convert(data);
                        String savedInfo = 'Export ready (${pretty.length} bytes).';
                        if (!kIsWeb) {
                          final fname = 'soulsync_export_${DateTime.now().millisecondsSinceEpoch}.json';
                          Directory targetDir = Directory('/storage/emulated/0/Download');
                          if (!await targetDir.exists()) {
                            targetDir = Directory.systemTemp;
                          }
                          final file = File('${targetDir.path}/$fname');
                          await file.writeAsString(pretty, flush: true);
                          savedInfo = 'Saved to: ${file.path}';
                        } else {
                          await Clipboard.setData(ClipboardData(text: pretty));
                          savedInfo = 'Copied JSON export (${pretty.length} bytes) to clipboard.';
                        }
                        setDlgState(() {
                          exportJson = pretty;
                          exportResultMsg = savedInfo;
                          isExporting = false;
                        });
                      } catch (e) {
                        setDlgState(() {
                          exportErr = ApiErrorHandler.friendlyMessage(e);
                          isExporting = false;
                        });
                      }
                    },
              child: Text(isExporting ? 'Exporting...' : 'Export JSON Archive'),
            ),
          ],
        ),
      ),
    );
  }

  void _showUnpairConfirmation(SoulSyncUser user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Disconnect from Partner? 💔', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
          'This will unlink your couple space. Your shared memories and letters will be safely preserved in your private archive. You can reconnect anytime with an invitation code.',
          style: TextStyle(fontSize: 13, color: ctx.ssTextSecondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Keep Connected')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(authProvider.notifier).disconnectPartner();
                if (!mounted) return;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(content: Text('Couple space unlinked. Shared memories securely preserved.')),
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(content: Text(ApiErrorHandler.friendlyMessage(e))),
                );
              }
            },
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountConfirmation() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Account? ⚠️', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
          'Are you sure you want to permanently delete your SoulSync account? All personal data, private keys, and profile records will be permanently removed. Shared couple memories will be archived according to your couple retention settings.',
          style: TextStyle(fontSize: 13, color: ctx.ssTextSecondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(authRepositoryProvider).deleteAccount();
              if (mounted) context.go(RouteNames.login);
            },
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final themeMode = ref.watch(themeModeProvider);
    final userName = (user?.displayName.isNotEmpty ?? false) ? user!.displayName : 'You';
    final userEmail = user?.email ?? '';
    final partnerName = user?.isConnectedToPartner == true ? (user?.partnerName ?? 'Partner') : 'Not connected';
    final inviteCode = user?.inviteCode ?? '';
    final avatarUrl = user?.avatarUrl;

    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(
        title: const Text('Profile & Settings 👤'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          children: [
            // User Header Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: context.ssSurface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: context.ssBorder, width: 1.2),
                boxShadow: [
                  BoxShadow(color: AppColors.primary.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4)),
                ],
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      if (user != null) _showAvatarPicker(user);
                    },
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 34,
                          backgroundColor: AppColors.primary.withOpacity(0.12),
                          backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                          child: avatarUrl == null
                              ? Text(
                                  userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.primary),
                                )
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                            child: const Icon(Icons.camera_alt, size: 12, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(userName, style: AppTypography.headlineSmall.copyWith(color: context.ssTextPrimary)),
                        const SizedBox(height: 2),
                        Text(userEmail, style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary)),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: (user?.isConnectedToPartner == true ? AppColors.success : context.ssPrimary).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            user?.isConnectedToPartner == true ? 'Connected Couple Space 🔒' : 'Not Connected Yet',
                            style: TextStyle(
                              color: user?.isConnectedToPartner == true ? AppColors.success : context.ssPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.edit_outlined, color: context.ssPrimary),
                    onPressed: () {
                      if (user != null) _showEditProfileDialog(user);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Couple Space & Unique Invite Code Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: context.ssSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: context.ssBorder, width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.favorite_rounded, color: context.ssAccent, size: 20),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Space with $partnerName',
                                style: AppTypography.titleLarge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (user?.isConnectedToPartner == true)
                        TextButton(
                          onPressed: () {
                            if (user != null) _showUnpairConfirmation(user);
                          },
                          child: const Text('Unpair', style: TextStyle(color: AppColors.error, fontSize: 12)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (user?.isConnectedToPartner == true) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: context.ssInputFill,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: context.ssBorder),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: context.ssPrimary.withValues(alpha: 0.16),
                            child: Text(
                              partnerName.isNotEmpty ? partnerName[0].toUpperCase() : 'P',
                              style: TextStyle(color: context.ssPrimary, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  partnerName,
                                  style: AppTypography.titleMedium.copyWith(color: context.ssTextPrimary),
                                ),
                                Text(
                                  'Connected • Private Couple Space Active',
                                  style: AppTypography.caption.copyWith(color: AppColors.success),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => context.go(RouteNames.home),
                        icon: const Icon(Icons.dashboard_rounded, size: 18),
                        label: const Text('Open Couple Dashboard'),
                      ),
                    ),
                  ] else ...[
                    Text(
                      'Your private invitation code:',
                      style: TextStyle(fontSize: 12, color: context.ssTextSecondary),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: context.ssInputFill,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: context.ssBorder),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            inviteCode,
                            style: AppTypography.titleLarge.copyWith(
                              letterSpacing: 2.2,
                              color: context.ssPrimary,
                            ),
                          ),
                          InkWell(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: inviteCode));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Copied invite code: $inviteCode to clipboard!')),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'Copy Code',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Appearance / Theme Switcher (Light / Dark / System)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.ssSurface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: context.ssBorder, width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.palette_outlined, color: context.ssPrimary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'App Appearance & Contrast',
                          style: AppTypography.titleLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded, size: 16), label: Text('System')),
                      ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded, size: 16), label: Text('Light')),
                      ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded, size: 16), label: Text('Dark')),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (sel) {
                      if (sel.isNotEmpty) {
                        ref.read(themeModeProvider.notifier).setThemeMode(sel.first);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Settings Tiles & Actions
            _SettingsTile(
              icon: Icons.hub_outlined,
              title: 'Connected Social Accounts',
              subtitle: (user?.socialAccount != null && user!.socialAccount!.isNotEmpty)
                  ? '${user.socialProvider?.toUpperCase() ?? 'SOCIAL'}: ${user.socialAccount}'
                  : 'Connect Google or other social accounts',
              onTap: () {
                if (user != null) _showSocialAccountsDialog(user);
              },
            ),
            _SettingsTile(
              icon: Icons.mark_email_read_outlined,
              title: 'Change Email',
              subtitle: 'Update email address with OTP verification',
              onTap: () {
                if (user != null) _showChangeEmailDialog(user);
              },
            ),
            _SettingsTile(
              icon: Icons.lock_outline_rounded,
              title: 'Change Password',
              subtitle: 'Update account password with policy',
              onTap: () {
                if (user != null) _showChangePasswordDialog(user);
              },
            ),
            _SettingsTile(
              icon: Icons.notifications_active_outlined,
              title: 'Notification Preferences',
              subtitle: 'Manage chat, pulse, daily questions & quiet hours',
              onTap: _showNotificationPreferencesDialog,
            ),
            _SettingsTile(
              icon: Icons.visibility_outlined,
              title: 'Privacy & Visibility',
              subtitle: 'Control online status, last-seen & read receipts',
              onTap: _showPrivacyPreferencesDialog,
            ),
            _SettingsTile(
              icon: Icons.devices_rounded,
              title: 'Active Sessions & Devices',
              subtitle: 'View active logins and sign out other devices',
              onTap: () {
                if (user != null) _showActiveSessionsDialog(user);
              },
            ),
            _SettingsTile(
              icon: Icons.help_outline_rounded,
              title: 'Help & Support',
              subtitle: 'FAQs, bug reports & support tickets',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpSupportScreen())),
            ),
            _SettingsTile(
              icon: Icons.file_download_outlined,
              title: 'Download Personal Data',
              subtitle: 'Export your account archive & memory records',
              onTap: () {
                if (user != null) _showDownloadDataDialog(user);
              },
            ),
            const SizedBox(height: 24),

            // Sign Out
            OutlinedButton(
              onPressed: () async {
                await ref.read(authRepositoryProvider).signOut();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary, width: 1.5),
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.logout_rounded, size: 20),
                  SizedBox(width: 8),
                  Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Delete Account
            TextButton(
              onPressed: _showDeleteAccountConfirmation,
              child: const Text(
                'Delete Account Permanently',
                style: TextStyle(color: AppColors.error, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: context.ssSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.ssBorder, width: 1.2),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onTap: onTap,
          leading: CircleAvatar(
            backgroundColor: context.ssPrimary.withValues(alpha: 0.12),
            child: Icon(icon, color: context.ssPrimary, size: 20),
          ),
          title: Text(title, style: AppTypography.titleMedium),
          subtitle: Text(subtitle, style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary)),
          trailing: Icon(Icons.arrow_forward_ios_rounded, size: 14, color: context.ssTextHint),
        ),
      ),
    );
  }
}
