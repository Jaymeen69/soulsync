import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/router/route_names.dart';
import '../../../../core/services/app_config_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../widgets/partner_connected_animation.dart';
import '../widgets/qr_connection_widgets.dart';
import '../../../together/presentation/screens/relationship_hub_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  List<Map<String, dynamic>> _memories = [];
  bool _isLoadingMemories = false;
  Map<String, dynamic>? _coupleStatus;
  Map<String, dynamic>? _streakData;
  Map<String, dynamic>? _nextCountdown;
  List<Map<String, dynamic>> _notifications = [];
  String? _apiError;
  bool _isFetching = false;
  Timer? _pairingPollTimer;
  bool _showingPairAnim = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!mounted) return;
      final cur = ref.read(currentUserProvider);
      if (cur != null && cur.isConnectedToPartner && (cur.coupleId ?? '').isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('soulsync_celebrated_couple_${cur.id}', cur.coupleId!);
      }
      if (!mounted) return;
      AppConfigService.instance.sync();
      _fetchHomeData();
      ref.read(authProvider.notifier).syncDeviceTimezone();
      _syncPairingPollTimer();
    });
  }

  @override
  void dispose() {
    _pairingPollTimer?.cancel();
    super.dispose();
  }

  void _syncPairingPollTimer() {
    final user = ref.read(currentUserProvider);
    if (user != null && !user.isConnectedToPartner) {
      _pairingPollTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted) _fetchHomeData(showLoading: false);
      });
    } else {
      _pairingPollTimer?.cancel();
      _pairingPollTimer = null;
    }
  }

  Future<void> _maybeCelebrateNewPairing(
    SoulSyncUser? prevUser,
    SoulSyncUser? nextUser, {
    String? partnerAvatarUrl,
  }) async {
    if (!mounted || _showingPairAnim) return;
    if (prevUser == null || nextUser == null) return;
    if (prevUser.isConnectedToPartner || !nextUser.isConnectedToPartner) return;
    final cid = nextUser.coupleId ?? '';
    if (cid.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final key = 'soulsync_celebrated_couple_${nextUser.id}';
    if (prefs.getString(key) == cid) return;
    await prefs.setString(key, cid);
    if (!mounted) return;

    _showingPairAnim = true;
    try {
      await PartnerConnectedAnimationDialog.show(
        context,
        userName: nextUser.displayName,
        userAvatarUrl: nextUser.avatarUrl,
        partnerName: nextUser.partnerName ?? 'Your Partner',
        partnerAvatarUrl: partnerAvatarUrl,
      );
    } finally {
      _showingPairAnim = false;
    }
  }

  Future<void> _fetchHomeData({bool showLoading = true}) async {
    if (_isFetching) return;
    final user = ref.read(currentUserProvider);
    if (user == null) {
      if (mounted) {
        setState(() {
          _memories = [];
          _coupleStatus = null;
          _streakData = null;
          _notifications = [];
          _apiError = null;
        });
      }
      return;
    }

    _isFetching = true;
    if (showLoading && _memories.isEmpty && mounted) {
      setState(() {
        _isLoadingMemories = true;
        _apiError = null;
      });
    } else if (_apiError != null && mounted) {
      setState(() => _apiError = null);
    }
    try {
      // 1. Fetch couple status (source of truth for pairing, partner info, relationship date)
      final coupleRes = await http.get(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/couple/status?user_id=${Uri.encodeComponent(user.id)}&email=${Uri.encodeComponent(user.email)}'),
        headers: AuthNotifier.authHeaders(),
      ).timeout(const Duration(seconds: 25));

      Map<String, dynamic>? couplePayload;
      final prevUser = ref.read(currentUserProvider);
      if (coupleRes.statusCode == 200) {
        couplePayload = jsonDecode(coupleRes.body) as Map<String, dynamic>;
        await ref.read(authProvider.notifier).syncFromCoupleStatus(couplePayload);
        if (mounted) setState(() => _coupleStatus = couplePayload);
      } else {
        if (mounted) setState(() => _apiError = 'Unable to refresh relationship status (${coupleRes.statusCode}).');
      }

      final updatedUser = ref.read(currentUserProvider);
      _syncPairingPollTimer();
      final pAvatar = (couplePayload?['partner'] as Map<String, dynamic>?)?['avatar_url'] as String?;
      await _maybeCelebrateNewPairing(prevUser, updatedUser, partnerAvatarUrl: pAvatar);
      final activeCoupleId = (couplePayload?['couple'] as Map<String, dynamic>?)?['id'] as String? ?? updatedUser?.coupleId;

      if (activeCoupleId != null && activeCoupleId.isNotEmpty) {
        // Streaks (only when connected)
        final streakRes = await http.get(
          Uri.parse('${AuthNotifier.apiBaseUrl}/api/streaks?couple_id=${Uri.encodeComponent(activeCoupleId)}'),
          headers: AuthNotifier.authHeaders(),
        ).timeout(const Duration(seconds: 25));
        if (streakRes.statusCode == 200) {
          final sData = jsonDecode(streakRes.body) as Map<String, dynamic>;
          if (mounted) setState(() => _streakData = sData['streak'] as Map<String, dynamic>?);
        }

        // Memories (only when connected)
        final memRes = await http.get(
          Uri.parse('${AuthNotifier.apiBaseUrl}/api/memories?couple_id=${Uri.encodeComponent(activeCoupleId)}'),
          headers: AuthNotifier.authHeaders(),
        ).timeout(const Duration(seconds: 25));
        if (memRes.statusCode == 200) {
          final data = jsonDecode(memRes.body) as Map<String, dynamic>;
          final list = (data['memories'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
          if (mounted) setState(() => _memories = list);
        }

        // Next Confirmed Meeting Countdown (only when connected)
        try {
          final cdRes = await http.get(
            Uri.parse('${AuthNotifier.apiBaseUrl}/api/countdown?couple_id=${Uri.encodeComponent(activeCoupleId)}'),
            headers: AuthNotifier.authHeaders(),
          ).timeout(const Duration(seconds: 15));
          if (cdRes.statusCode == 200 && mounted) {
            final cdData = jsonDecode(cdRes.body) as Map<String, dynamic>;
            setState(() => _nextCountdown = cdData['countdown'] as Map<String, dynamic>?);
          }
        } catch (_) {}
      } else {
        if (mounted) {
          setState(() {
            _streakData = null;
            _memories = [];
          });
        }
      }

      // Notifications for this user
      final notifRes = await http.get(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/notifications?user_id=${Uri.encodeComponent(user.id)}'),
      ).timeout(const Duration(seconds: 25));
      if (notifRes.statusCode == 200) {
        final nData = jsonDecode(notifRes.body) as Map<String, dynamic>;
        final nList = (nData['notifications'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
        if (mounted) setState(() => _notifications = nList);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _apiError = 'Offline or server unreachable. Pull down to retry.');
      }
    } finally {
      _isFetching = false;
      if (mounted && _isLoadingMemories) setState(() => _isLoadingMemories = false);
    }
  }

  void _showConnectPartnerDialog(BuildContext context, SoulSyncUser user) {
    if (user.isConnectedToPartner) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('You are already connected with ${user.partnerName ?? 'your partner'}.')),
      );
      return;
    }
    final codeCtrl = TextEditingController();
    bool isSubmitting = false;
    String? dialogError;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.link_rounded, color: AppColors.primary),
              SizedBox(width: 8),
              Text('Quick Connection', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter your partner\'s invitation code (e.g. SOUL-1234) to send a connection request:',
                style: TextStyle(fontSize: 13, color: ctx.ssTextSecondary),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(color: ctx.ssTextPrimary),
                decoration: InputDecoration(
                  hintText: 'e.g. SOUL-1234',
                  filled: true,
                  fillColor: ctx.ssSurfaceVariant,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(
                  dialogError!,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final code = codeCtrl.text.trim();
                      if (code.isEmpty) {
                        setDlgState(() => dialogError = 'Please enter your partner\'s invitation code.');
                        return;
                      }
                      setDlgState(() {
                        isSubmitting = true;
                        dialogError = null;
                      });
                      try {
                        final prevUser = ref.read(currentUserProvider);
                        final res = await ref.read(authRepositoryProvider).connectPartner(code);
                        final nextUser = ref.read(currentUserProvider);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          await _maybeCelebrateNewPairing(prevUser, nextUser);
                          if (!mounted) return;
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(content: Text('✨ ${res["message"] ?? "Connection request sent!"}')),
                          );
                          await _fetchHomeData(showLoading: false);
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlgState(() {
                            isSubmitting = false;
                            dialogError = e.toString().replaceFirst('Exception: ', '');
                          });
                        }
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Connect'),
            ),
          ],
        ),
      ),
    );
  }

  void _showMemoryDetail(Map<String, dynamic> memory) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Memory Image or Banner
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                child: Container(
                  height: 200,
                  width: double.infinity,
                  color: AppColors.primary.withOpacity(0.1),
                  child: memory['image_url'] != null && (memory['image_url'] as String).isNotEmpty
                      ? Image.network(
                          memory['image_url'] as String,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Center(
                            child: Icon(Icons.favorite_rounded, size: 60, color: AppColors.accent),
                          ),
                        )
                      : const Center(
                          child: Icon(Icons.favorite_rounded, size: 60, color: AppColors.accent),
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            memory['tag'] ?? 'Moment',
                            style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ),
                        Text(
                          memory['date'] ?? 'Recent',
                          style: const TextStyle(color: AppColors.textHint, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      memory['title'] ?? 'Our Memory',
                      style: AppTypography.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      memory['caption'] ?? 'A special moment saved in your shared couple vault.',
                      style: AppTypography.bodyMedium.copyWith(color: ctx.ssTextSecondary),
                    ),
                    const SizedBox(height: 20),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  void _showNotificationsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.notifications_active_rounded, color: AppColors.primary),
            SizedBox(width: 8),
            Text('Notifications 💌', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: _notifications.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('No new notifications right now. Everything is peaceful and sweet 💕', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: _notifications.length,
                  itemBuilder: (ctx, idx) {
                    final n = _notifications[idx];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primary.withOpacity(0.1),
                        child: const Icon(Icons.favorite, color: AppColors.accent, size: 18),
                      ),
                      title: Text(n['title'] ?? 'SoulSync Update', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      subtitle: Text(n['body'] ?? '', style: const TextStyle(fontSize: 12)),
                      trailing: Text(n['created_at'] ?? '', style: const TextStyle(fontSize: 10, color: AppColors.textHint)),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final user = ref.read(currentUserProvider);
              await http.post(
                Uri.parse('${AuthNotifier.apiBaseUrl}/api/notifications/read'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({'user_id': user?.id}),
              );
              setState(() => _notifications.clear());
            },
            child: const Text('Mark All Read'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showGiftShopModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.ssSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Virtual Gift Shop 🎁', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ctx.ssTextPrimary)),
              ],
            ),
            const SizedBox(height: 6),
            Text('Send a surprise digital token of affection straight to partner\'s chat:', style: TextStyle(fontSize: 12, color: ctx.ssTextSecondary)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _GiftItemCard(emoji: '🌹', name: 'Red Rose', desc: '10 Coins', onTap: () => _sendGiftFromShop('🌹', 'Digital Red Rose')),
                _GiftItemCard(emoji: '🧸', name: 'Teddy Bear', desc: '25 Coins', onTap: () => _sendGiftFromShop('🧸', 'Cuddle Teddy')),
                _GiftItemCard(emoji: '💛', name: 'Gold Locket', desc: '50 Coins', onTap: () => _sendGiftFromShop('💛', 'Golden Heart Locket')),
                _GiftItemCard(emoji: '🎁', name: 'Surprise Box', desc: '30 Coins', onTap: () => _sendGiftFromShop('🎁', 'Starlight Box')),
                _GiftItemCard(emoji: '💍', name: 'Diamond Ring', desc: '100 Coins', onTap: () => _sendGiftFromShop('💍', 'Eternal Diamond Ring')),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _sendGiftFromShop(String emoji, String giftName) async {
    Navigator.pop(context);
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final coupleId = user.coupleId ?? 'c_u5_u4';

    await http.post(
      Uri.parse('${AuthNotifier.apiBaseUrl}/api/gifts/send'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'couple_id': coupleId,
        'sender_id': user.id,
        'sender_name': user.displayName,
        'gift_name': giftName,
        'emoji': emoji,
        'message': 'Sent $giftName to you with all my love $emoji',
      }),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('✨ Sent $giftName to ${user.partnerName ?? "partner"}!')));
  }

  Future<void> _pickRelationshipStartDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Select Relationship Start Date',
    );
    if (picked == null || !mounted) return;
    try {
      await ref.read(authProvider.notifier).setRelationshipStartDate(picked);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Relationship start date saved (${DateFormat('MMM d, y').format(picked)}).')),
        );
        await _fetchHomeData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Future<void> _respondToInvite(String requestId, bool accept) async {
    try {
      final endpoint = accept ? '/api/couple/accept' : '/api/couple/reject';
      final res = await http
          .post(
            Uri.parse('${AuthNotifier.apiBaseUrl}$endpoint'),
            headers: AuthNotifier.authHeaders(),
            body: jsonEncode({'request_id': requestId}),
          )
          .timeout(const Duration(seconds: 25));
      final raw = res.body.trim();
      Map<String, dynamic> body = {};
      if (raw.isNotEmpty) {
        try {
          body = jsonDecode(raw) as Map<String, dynamic>;
        } catch (_) {}
      }
      if (!mounted) return;
      final msg = body['message'] ??
          body['error'] ??
          (res.statusCode >= 400 ? 'Unable to update request (${res.statusCode}).' : 'Updated');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg.toString())),
      );
      await _fetchHomeData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update request: $e')),
        );
      }
    }
  }

  String _greetingText() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _formatPartnerTime(int offsetMinutes) {
    final partnerDt = DateTime.now().toUtc().add(Duration(minutes: offsetMinutes));
    return '${partnerDt.hour.toString().padLeft(2, '0')}:${partnerDt.minute.toString().padLeft(2, '0')}';
  }

  String _formatTzDiff(int partnerOffsetMinutes) {
    final myOffset = DateTime.now().timeZoneOffset.inMinutes;
    final diff = partnerOffsetMinutes - myOffset;
    if (diff == 0) return 'Same timezone';
    final sign = diff > 0 ? '+' : '-';
    final absM = diff.abs();
    final h = absM ~/ 60;
    final m = absM % 60;
    return m == 0 ? '$sign${h}h' : '$sign${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<SoulSyncUser?>(currentUserProvider, (prev, next) {
      if (prev?.id != next?.id) {
        _fetchHomeData();
      }
    });
    final user = ref.watch(currentUserProvider);

    final userName = (user?.displayName.isNotEmpty ?? false) ? user!.displayName : 'You';
    final coupleMap = _coupleStatus?['couple'] as Map<String, dynamic>?;
    final partnerMap = _coupleStatus?['partner'] as Map<String, dynamic>?;
    final bool isConnected = (coupleMap != null) || (user?.isConnectedToPartner ?? false);
    final String? partnerName = isConnected
        ? (partnerMap?['name'] as String? ?? user?.partnerName)
        : null;
    final String userInviteCode = user?.inviteCode ?? '';

    final String? relStartStr = coupleMap?['relationship_start_date'] as String?;
    final DateTime? relStartDate = relStartStr != null
        ? DateTime.tryParse(relStartStr)
        : user?.relationshipStartDate;
    final int? daysTogether = relStartDate != null
        ? (DateTime.now().difference(DateTime(relStartDate.year, relStartDate.month, relStartDate.day)).inDays + 1).clamp(1, 999999)
        : null;
    int? daysUntilAnniversary;
    if (relStartDate != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      var nextAnniv = DateTime(today.year, relStartDate.month, relStartDate.day);
      if (nextAnniv.isBefore(today)) {
        nextAnniv = DateTime(today.year + 1, relStartDate.month, relStartDate.day);
      }
      daysUntilAnniversary = nextAnniv.difference(today).inDays;
    }

    final pendingRequests = (_coupleStatus?['pending_requests'] as List<dynamic>?)
            ?.cast<Map<String, dynamic>>() ??
        const [];
    final outgoingRequests = (_coupleStatus?['outgoing_requests'] as List<dynamic>?)
            ?.cast<Map<String, dynamic>>() ??
        const [];

    final bool partnerOnline = partnerMap?['is_online'] as bool? ?? false;
    final bool showPartnerPresence = partnerMap?['show_online_status'] as bool? ?? true;
    final int? partnerTzOffset = partnerMap?['timezone_offset_minutes'] as int?;

    return Scaffold(
      backgroundColor: context.ssBg,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (!isConnected) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Connect with your partner first to start chatting.')),
            );
            return;
          }
          context.push(RouteNames.chat);
        },
        backgroundColor: context.ssPrimary,
        foregroundColor: context.ssOnPrimary,
        elevation: 4,
        icon: Icon(Icons.chat_bubble_rounded, color: context.ssOnPrimary, size: 20),
        label: Text(
          'Couple Chat',
          style: AppTypography.labelLarge.copyWith(color: context.ssOnPrimary),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetchHomeData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_apiError != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).colorScheme.error.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.cloud_off_rounded, color: Theme.of(context).colorScheme.error, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _apiError!,
                            style: TextStyle(color: context.ssTextPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                        TextButton(onPressed: _fetchHomeData, child: const Text('Retry')),
                      ],
                    ),
                  ),

                // Top Bar: Genuine Partner Presence & User Greeting
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_greetingText()}, $userName 💞',
                            style: AppTypography.headlineMedium.copyWith(color: context.ssTextPrimary),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          if (!isConnected)
                            Text(
                              outgoingRequests.isNotEmpty
                                  ? 'Pending partner invitation sent'
                                  : 'Not connected with a partner yet',
                              style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary),
                            )
                          else if (showPartnerPresence)
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: partnerOnline ? AppColors.success : context.ssTextHint,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  partnerOnline
                                      ? '${partnerName ?? 'Partner'} is online'
                                      : '${partnerName ?? 'Partner'} is offline',
                                  style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary),
                                ),
                              ],
                            )
                          else
                            Text(
                              'Connected with ${partnerName ?? 'Partner'}',
                              style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary),
                            ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: _showNotificationsDialog,
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: context.ssPrimary.withValues(alpha: 0.16),
                            child: Icon(Icons.notifications_none_rounded, color: context.ssPrimary),
                          ),
                          if (_notifications.isNotEmpty)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: const BoxDecoration(color: Color(0xFFE94057), shape: BoxShape.circle),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Hero Relationship Card (Dynamic — never shows hardcoded 342 Days!)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: !isConnected
                      ? Column(
                          children: [
                            _AvatarBubble(
                              name: userName,
                              initial: userName.isNotEmpty ? userName[0].toUpperCase() : 'Y',
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Connect with your partner',
                              textAlign: TextAlign.center,
                              style: AppTypography.headlineMedium.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Pair via invitation code or QR code to unlock shared days together, live chat, memories, and music.',
                              textAlign: TextAlign.center,
                              style: AppTypography.bodySmall.copyWith(
                                color: Colors.white.withValues(alpha: 0.92),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: AppColors.primary,
                                  ),
                                  onPressed: user == null ? null : () => _showConnectPartnerDialog(context, user),
                                  icon: const Icon(Icons.link_rounded, size: 18),
                                  label: const Text('Enter Partner Code'),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.white70),
                                  ),
                                  onPressed: () async {
                                    final prevUser = ref.read(currentUserProvider);
                                    final res = await Navigator.push<Map<String, dynamic>>(
                                      context,
                                      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
                                    );
                                    final nextUser = ref.read(currentUserProvider);
                                    if (res != null && context.mounted) {
                                      await _maybeCelebrateNewPairing(prevUser, nextUser);
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(res['message'] as String? ?? 'Connected with partner!')),
                                      );
                                      await _fetchHomeData();
                                    }
                                  },
                                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                                  label: const Text('Scan QR'),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _AvatarBubble(
                                  name: userName,
                                  initial: userName.isNotEmpty ? userName[0].toUpperCase() : 'Y',
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 18,
                                        height: 1.5,
                                        color: Colors.white.withValues(alpha: 0.4),
                                      ),
                                      Container(
                                        margin: const EdgeInsets.symmetric(horizontal: 6),
                                        padding: const EdgeInsets.all(9),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.18),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white.withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.all_inclusive_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                      ),
                                      Container(
                                        width: 18,
                                        height: 1.5,
                                        color: Colors.white.withValues(alpha: 0.4),
                                      ),
                                    ],
                                  ),
                                ),
                                _AvatarBubble(
                                  name: partnerName ?? 'Partner',
                                  initial: (partnerName != null && partnerName.isNotEmpty) ? partnerName[0].toUpperCase() : 'P',
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            if (daysTogether != null && relStartDate != null) ...[
                              Text(
                                '$daysTogether ${daysTogether == 1 ? 'Day' : 'Days'} Together',
                                style: AppTypography.headlineLarge.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: _pickRelationshipStartDate,
                                child: Text(
                                  'Since ${DateFormat('MMMM d, y').format(relStartDate)} • Tap to edit',
                                  style: AppTypography.bodySmall.copyWith(
                                    color: Colors.white.withValues(alpha: 0.92),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  if (daysUntilAnniversary != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        daysUntilAnniversary == 0
                                            ? '🥂 Happy Anniversary Today!'
                                            : '🎉 Anniversary in $daysUntilAnniversary ${daysUntilAnniversary == 1 ? 'day' : 'days'}',
                                        style: AppTypography.caption.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  for (final m in const [7, 30, 100, 365])
                                    if (daysTogether >= m)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          m == 365 ? '👑 1 Year Milestone' : '✨ $m Days Milestone',
                                          style: AppTypography.caption.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                ],
                              ),
                            ] else ...[
                              Text(
                                'Set your relationship start date',
                                style: AppTypography.headlineSmall.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.primary,
                                ),
                                onPressed: _pickRelationshipStartDate,
                                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                                label: const Text('Choose Start Date'),
                              ),
                            ],
                          ],
                        ),
                ),
                const SizedBox(height: 16),

                // Time Card: Show ONLY user local time when unpaired; show genuine partner timezone when connected
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: context.ssSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: context.ssBorder, width: 1.2),
                  ),
                  child: !isConnected
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Column(
                                children: [
                                  Text(
                                    'Your Local Time (${DateTime.now().timeZoneName})',
                                    style: TextStyle(fontSize: 11, color: context.ssTextSecondary, fontWeight: FontWeight.bold),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
                                    style: AppTypography.headlineSmall.copyWith(color: context.ssPrimary),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Column(
                              children: [
                                Text('Your Time ☀️', style: TextStyle(fontSize: 11, color: context.ssTextSecondary, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 2),
                                Text(
                                  '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
                                  style: AppTypography.headlineSmall.copyWith(color: context.ssPrimary),
                                ),
                              ],
                            ),
                            Container(height: 28, width: 1, color: context.ssBorder),
                            Column(
                              children: [
                                Text('${partnerName ?? 'Partner'}\'s Time', style: TextStyle(fontSize: 11, color: context.ssTextSecondary, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 2),
                                if (partnerTzOffset != null) ...[
                                  Text(
                                    _formatPartnerTime(partnerTzOffset),
                                    style: AppTypography.headlineSmall.copyWith(color: context.ssAccent),
                                  ),
                                  Text(
                                    _formatTzDiff(partnerTzOffset),
                                    style: TextStyle(fontSize: 10, color: context.ssTextSecondary),
                                  ),
                                ] else
                                  Text(
                                    'Timezone unavailable',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.ssTextSecondary),
                                  ),
                              ],
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 16),

                // Daily Connection Streak Banner (only when connected & real streak loaded)
                if (isConnected && _streakData != null) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.ssSurface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFFF9800).withValues(alpha: 0.45), width: 1.2),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: const BoxDecoration(color: Color(0xFFFF9800), shape: BoxShape.circle),
                          child: const Text('🔥', style: TextStyle(fontSize: 22)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_streakData!["current_streak"] ?? 0} Day Connection Streak',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.ssTextPrimary),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _streakData!["milestone"] as String? ?? 'Keep connecting daily!',
                                style: TextStyle(fontSize: 12, color: context.ssTextSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                if (isConnected && _nextCountdown != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: InkWell(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RelationshipHubScreen(initialTab: 0))),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: context.ssSurface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: context.ssPrimary.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.flight_takeoff_rounded, color: context.ssPrimary, size: 28),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Reunion: ${(_nextCountdown!['plan']?['title'] ?? 'Upcoming').toString()}',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: context.ssTextPrimary),
                                  ),
                                  Text(
                                    '${_nextCountdown!['days'] ?? 0}d ${_nextCountdown!['hours'] ?? 0}h ${_nextCountdown!['minutes'] ?? 0}m remaining',
                                    style: TextStyle(fontSize: 12, color: context.ssPrimary, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: context.ssTextSecondary),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Pending Partner Invitations (if any)
                if (pendingRequests.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: context.ssSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: context.ssPrimary.withValues(alpha: 0.45)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Pending Partner Invitations', style: AppTypography.titleLarge.copyWith(color: context.ssTextPrimary)),
                        const SizedBox(height: 8),
                        ...pendingRequests.map((req) => Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${req["from_name"] ?? "Someone"} wants to connect with you',
                                      style: TextStyle(color: context.ssTextPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _respondToInvite(req['id'] as String, false),
                                    child: const Text('Decline'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => _respondToInvite(req['id'] as String, true),
                                    child: const Text('Accept'),
                                  ),
                                ],
                              ),
                            )),
                      ],
                    ),
                  ),
                ],

                // Quick Connection Card (3 Actions: Enter Partner Code, My QR Code, Scan Partner QR Code)
                if (!isConnected) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: context.ssSurface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: context.ssBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.qr_code_2_rounded, color: context.ssPrimary, size: 22),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Quick Connection',
                                style: AppTypography.titleLarge.copyWith(color: context.ssTextPrimary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Share your invitation code or QR code, or scan your partner\'s QR code to connect:',
                          style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary),
                        ),
                        if (userInviteCode.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: context.ssSurfaceVariant,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  userInviteCode,
                                  style: AppTypography.titleLarge.copyWith(
                                    letterSpacing: 2.2,
                                    color: context.ssPrimary,
                                  ),
                                ),
                                InkWell(
                                  onTap: () {
                                    Clipboard.setData(ClipboardData(text: userInviteCode));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Copied code $userInviteCode to clipboard!')),
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      'Copy Code',
                                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: user == null ? null : () => _showConnectPartnerDialog(context, user),
                                icon: const Icon(Icons.keyboard_rounded, size: 16),
                                label: const Text('Enter Code', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => showMyQrCodeSheet(context, ref),
                                icon: const Icon(Icons.qr_code_rounded, size: 16),
                                label: const Text('My QR', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  final prevUser = ref.read(currentUserProvider);
                                  final res = await Navigator.push<Map<String, dynamic>>(
                                    context,
                                    MaterialPageRoute(builder: (_) => const QrScannerScreen()),
                                  );
                                  final nextUser = ref.read(currentUserProvider);
                                  if (res != null && context.mounted) {
                                    await _maybeCelebrateNewPairing(prevUser, nextUser);
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(res['message'] as String? ?? 'Connected with partner!')),
                                    );
                                    await _fetchHomeData();
                                  }
                                },
                                icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
                                label: const Text('Scan QR', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // Quick Action Shortcuts
                Text('Instant Signals', style: AppTypography.headlineSmall.copyWith(color: context.ssTextPrimary)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionCard(
                        title: 'Love Pulse',
                        subtitle: isConnected ? 'Tap to buzz' : 'Pair first',
                        icon: Icons.favorite_rounded,
                        color: AppColors.pulseLove,
                        onTap: () => context.go(RouteNames.connect),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionCard(
                        title: 'Mood Sync',
                        subtitle: isConnected ? 'Share feel' : 'Pair first',
                        icon: Icons.sentiment_very_satisfied_rounded,
                        color: AppColors.pulseKiss,
                        onTap: () => context.go(RouteNames.connect),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionCard(
                        title: 'Gift Shop',
                        subtitle: isConnected ? 'Send surprise' : 'Pair first',
                        icon: Icons.card_giftcard_rounded,
                        color: const Color(0xFFFF9800),
                        onTap: isConnected
                            ? _showGiftShopModal
                            : () => ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Connect with your partner to send gifts.')),
                                ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Listen Together Music Shortcut Card
                InkWell(
                  onTap: () => context.push(RouteNames.music),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2B144D), Color(0xFF8A2387), Color(0xFFE94057)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(color: const Color(0xFF8A2387).withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 5)),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.headphones_rounded, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Listen Together 🎵',
                                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                isConnected
                                    ? 'Two Hearts, One Song • Sync music live with ${partnerName ?? 'Partner'}'
                                    : 'Two Hearts, One Song • Connect with your partner to sync',
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 16),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Distance Between Us / SoulSafe Card
                InkWell(
                  onTap: () => context.push(RouteNames.safety),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1D1036), Color(0xFF6C3EBC)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(color: AppColors.primary.withValues(alpha: 0.22), blurRadius: 12, offset: const Offset(0, 5)),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.shield_rounded, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Distance Between Us 🛡️',
                                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                isConnected
                                    ? 'Live location consent, travel speed & safety alerts with ${partnerName ?? 'Partner'}'
                                    : 'Live location consent & travel safety • Connect with your partner',
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 16),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Recent Memories Section (Genuine data or clean empty state — NO dummy memories)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Recent Memories',
                        style: AppTypography.headlineSmall.copyWith(color: context.ssTextPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go(RouteNames.memories),
                      child: const Text('View All'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_isLoadingMemories)
                  const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
                else if (_memories.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: context.ssSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: context.ssBorder),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.photo_library_outlined, size: 32, color: context.ssPrimary),
                        const SizedBox(height: 8),
                        Text(
                          isConnected ? 'Create your first memory together.' : 'Connect with your partner to share memories.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: context.ssTextSecondary),
                        ),
                      ],
                    ),
                  )
                else
                  SizedBox(
                    height: 160,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _memories.length,
                      itemBuilder: (context, index) {
                        final m = _memories[index];
                        return _MemoryThumbnail(
                          title: m['title'] ?? 'Our Memory',
                          date: m['date'] ?? 'Recently',
                          color: index % 2 == 0 ? const Color(0xFF6C3EBC) : const Color(0xFFE8498A),
                          onTap: () => _showMemoryDetail(m),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AvatarBubble extends StatelessWidget {
  const _AvatarBubble({required this.name, required this.initial});
  final String name;
  final String initial;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: Colors.white,
          child: Text(
            initial,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.primary),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          name,
          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.ssSurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 12),
            Text(title, style: AppTypography.titleLarge),
            const SizedBox(height: 2),
            Text(subtitle, style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary)),
          ],
        ),
      ),
    );
  }
}

class _MemoryThumbnail extends StatelessWidget {
  const _MemoryThumbnail({
    required this.title,
    required this.date,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String date;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 150,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.photo_library_rounded, color: color, size: 20),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  date,
                  style: TextStyle(color: context.ssTextSecondary, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


class _GiftItemCard extends StatelessWidget {
  final String emoji;
  final String name;
  final String desc;
  final VoidCallback onTap;

  const _GiftItemCard({required this.emoji, required this.name, required this.desc, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: context.ssInputFill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.ssBorder, width: 1.2),
        ),
        child: Column(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 28)),
            const SizedBox(height: 4),
            Text(name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: context.ssTextPrimary)),
            Text(desc, style: TextStyle(fontSize: 10, color: context.ssTextHint)),
          ],
        ),
      ),
    );
  }
}
