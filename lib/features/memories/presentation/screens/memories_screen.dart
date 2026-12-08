import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/services/app_config_service.dart';
import '../../../../shared/widgets/romantic_glass_card.dart';
import '../../../../shared/widgets/soulsync_button.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class MemoriesScreen extends ConsumerStatefulWidget {
  const MemoriesScreen({super.key});

  @override
  ConsumerState<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends ConsumerState<MemoriesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  bool _loading = true;
  final Uuid _uuid = const Uuid();

  List<Map<String, dynamic>> _memories = [];
  List<Map<String, dynamic>> _reminders = [];
  List<Map<String, dynamic>> _albums = [];
  List<Map<String, dynamic>> _timeline = [];
  List<Map<String, dynamic>> _letters = [];
  List<Map<String, dynamic>> _capsules = [];
  List<Map<String, dynamic>> _giftCatalog = [];
  List<Map<String, dynamic>> _giftHistory = [];
  List<Map<String, dynamic>> _surprises = [];
  List<Map<String, dynamic>> _appreciations = [];

  String _memFilter = 'all';
  String _memSearch = '';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 6, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await AppConfigService.instance.sync();
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final cid = Uri.encodeComponent(user.coupleId!);
    final hdrs = AuthNotifier.authHeaders();
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/memories?couple_id=$cid&filter=$_memFilter&q=${Uri.encodeComponent(_memSearch)}'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/memories/reminders?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/albums?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/timeline?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/letters?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/capsules?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/gifts/catalog'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/gifts/history?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/surprises?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/appreciations?couple_id=$cid'), headers: hdrs),
      ]);
      if (!mounted) return;
      List<Map<String, dynamic>> pick(int idx, String key) {
        if (results[idx].statusCode != 200) return [];
        final d = jsonDecode(results[idx].body) as Map<String, dynamic>;
        return (d[key] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
      }

      setState(() {
        _memories = pick(0, 'memories');
        _reminders = pick(1, 'on_this_day');
        _albums = pick(2, 'albums');
        _timeline = pick(3, 'events');
        _letters = pick(4, 'letters');
        _capsules = pick(5, 'capsules');
        _giftCatalog = pick(6, 'gifts');
        _giftHistory = pick(7, 'gifts');
        _surprises = pick(8, 'surprises');
        _appreciations = pick(9, 'appreciations');
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}$path'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode(body),
      );
      if (res.statusCode >= 400 && mounted) {
        final err = jsonDecode(res.body)['error'] ?? 'Request failed';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err.toString())));
      } else {
        await _loadAll();
      }
    } catch (_) {}
  }

  void _openCreateMemorySheet(String coupleId) {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    final tagsCtrl = TextEditingController();
    String category = 'Date';
    bool isFav = false;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('New Shared Memory', style: AppTypography.headlineSmall),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Memory Title *')),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Description')),
                const SizedBox(height: 8),
                TextField(controller: locCtrl, decoration: const InputDecoration(labelText: 'Location (Optional)')),
                const SizedBox(height: 8),
                TextField(controller: tagsCtrl, decoration: const InputDecoration(labelText: 'Tags (comma separated)')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  items: ['Date', 'Trip', 'Milestone', 'Cozy Day'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setS(() => category = v ?? 'Date'),
                  decoration: const InputDecoration(labelText: 'Category'),
                ),
                SwitchListTile(
                  title: const Text('Mark as Favourite'),
                  value: isFav,
                  onChanged: (v) => setS(() => isFav = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _post('/api/memories', {
                            'couple_id': coupleId,
                            'title': titleCtrl.text.trim(),
                            'description': descCtrl.text.trim(),
                            'location': locCtrl.text.trim(),
                            'category': category,
                            'tags': tagsCtrl.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
                            'is_favourite': isFav,
                            'status': 'draft',
                          });
                        },
                        child: const Text('Save Draft'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SoulSyncButton(
                        label: 'Publish',
                        onPressed: () {
                          Navigator.pop(ctx);
                          _post('/api/memories', {
                            'couple_id': coupleId,
                            'title': titleCtrl.text.trim(),
                            'description': descCtrl.text.trim(),
                            'location': locCtrl.text.trim(),
                            'category': category,
                            'tags': tagsCtrl.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
                            'is_favourite': isFav,
                            'status': 'published',
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openLetterComposer(String coupleId) {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final sigCtrl = TextEditingController();
    int scheduleHours = 0;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Write Love Letter', style: AppTypography.headlineSmall),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Letter Title *')),
                const SizedBox(height: 8),
                TextField(controller: bodyCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Your Message *')),
                const SizedBox(height: 8),
                TextField(controller: sigCtrl, decoration: const InputDecoration(labelText: 'Signature (Optional)')),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: scheduleHours,
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Send Immediately')),
                    DropdownMenuItem(value: 1, child: Text('Schedule +1 Hour (UTC)')),
                    DropdownMenuItem(value: 24, child: Text('Schedule Tomorrow (+24h UTC)')),
                  ],
                  onChanged: (v) => setS(() => scheduleHours = v ?? 0),
                  decoration: const InputDecoration(labelText: 'Delivery Timing'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _post('/api/letters/upsert', {
                            'couple_id': coupleId,
                            'title': titleCtrl.text.trim(),
                            'body': bodyCtrl.text.trim(),
                            'signature': sigCtrl.text.trim(),
                            'action': 'draft',
                          });
                        },
                        child: const Text('Draft'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SoulSyncButton(
                        label: scheduleHours > 0 ? 'Schedule' : 'Send Now',
                        onPressed: () {
                          Navigator.pop(ctx);
                          final payload = <String, dynamic>{
                            'couple_id': coupleId,
                            'title': titleCtrl.text.trim(),
                            'body': bodyCtrl.text.trim(),
                            'signature': sigCtrl.text.trim(),
                            'action': scheduleHours > 0 ? 'schedule' : 'send',
                            'timezone_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
                          };
                          if (scheduleHours > 0) {
                            payload['deliver_at_utc'] = DateTime.now().toUtc().add(Duration(hours: scheduleHours)).toIso8601String();
                          }
                          _post('/api/letters/upsert', payload);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openCapsuleComposer(String coupleId) {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    int unlockDays = 7;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Seal New Time Capsule', style: AppTypography.headlineSmall),
              const SizedBox(height: 10),
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Capsule Title *')),
              const SizedBox(height: 8),
              TextField(controller: msgCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Secret Future Message *')),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: unlockDays,
                items: const [
                  DropdownMenuItem(value: 1, child: Text('Unlock in 1 Day')),
                  DropdownMenuItem(value: 7, child: Text('Unlock in 7 Days')),
                  DropdownMenuItem(value: 30, child: Text('Unlock in 30 Days')),
                  DropdownMenuItem(value: 365, child: Text('Unlock in 1 Year')),
                ],
                onChanged: (v) => setS(() => unlockDays = v ?? 7),
                decoration: const InputDecoration(labelText: 'Server Unlock Time'),
              ),
              const SizedBox(height: 12),
              SoulSyncButton(
                label: 'Seal Capsule',
                onPressed: () {
                  Navigator.pop(ctx);
                  _post('/api/capsules/create', {
                    'couple_id': coupleId,
                    'title': titleCtrl.text.trim(),
                    'message': msgCtrl.text.trim(),
                    'unlock_at_utc': DateTime.now().toUtc().add(Duration(days: unlockDays)).toIso8601String(),
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isConnected = user != null && user.isConnectedToPartner;

    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(
        title: const Text('Memories & Vault'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadAll),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Memories 🖼️'),
            Tab(text: 'Albums & Timeline 📅'),
            Tab(text: 'Love Letters 💌'),
            Tab(text: 'Time Capsule ⏳'),
            Tab(text: 'Virtual Gifts 🎁'),
            Tab(text: 'Surprises & Gratitude ✨'),
          ],
        ),
      ),
      body: !isConnected
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Connect with your partner to unlock Shared Memories, Love Letters, Time Capsules & Virtual Gifts.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary),
                ),
              ),
            )
          : _loading
              ? Center(child: CircularProgressIndicator(color: context.ssPrimary))
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _buildMemoriesTab(user.coupleId!, user.id),
                    _buildAlbumsTimelineTab(user.coupleId!),
                    _buildLettersTab(user.coupleId!, user.id),
                    _buildCapsulesTab(user.coupleId!),
                    _buildGiftsTab(user.coupleId!, user.id),
                    _buildSurprisesAppreciationTab(user.coupleId!, user.id),
                  ],
                ),
    );
  }

  Widget _buildMemoriesTab(String coupleId, String uid) {
    if (!AppConfigService.instance.isFeatureEnabled('shared_memories')) {
      return Center(child: Text(AppConfigService.instance.unavailableMessage('shared_memories')));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_reminders.isNotEmpty) ...[
          RomanticGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('✨ On This Day', style: AppTypography.titleMedium.copyWith(color: context.ssPrimary)),
                ..._reminders.map((r) => Text('${r['title']} (${r['years_ago']} yr ago)', style: AppTypography.bodySmall)),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(hintText: 'Search memories or tags...', prefixIcon: Icon(Icons.search_rounded), isDense: true),
                onChanged: (v) {
                  _memSearch = v;
                  _loadAll();
                },
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: () => _openCreateMemorySheet(coupleId),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['all', 'mine', 'partner', 'favourites', 'drafts']
                .map((f) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(f.toUpperCase()),
                        selected: _memFilter == f,
                        onSelected: (_) {
                          _memFilter = f;
                          _loadAll();
                        },
                      ),
                    ))
                .toList(),
          ),
        ),
        const SizedBox(height: 10),
        if (_memories.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('No memories yet. Create your first shared memory!', textAlign: TextAlign.center, style: AppTypography.bodySmall),
          )
        else
          ..._memories.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RomanticGlassCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(child: Text(m['title'].toString(), style: AppTypography.titleMedium)),
                          IconButton(
                            icon: Icon(m['is_favourite'] == true ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: AppColors.primary),
                            onPressed: () => _post('/api/memories/update', {'memory_id': m['id'], 'is_favourite': !(m['is_favourite'] == true)}),
                          ),
                        ],
                      ),
                      if ((m['description'] ?? '').toString().isNotEmpty) Text(m['description'].toString(), style: AppTypography.bodySmall),
                      const SizedBox(height: 6),
                      Text(
                        '${m['memory_date'] ?? ''} • ${m['category'] ?? 'Date'} • ${m['author_name'] ?? ''}',
                        style: AppTypography.caption.copyWith(color: context.ssTextSecondary),
                      ),
                    ],
                  ),
                ),
              )),
      ],
    );
  }

  Widget _buildAlbumsTimelineTab(String coupleId) {
    final albCtrl = TextEditingController();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: TextField(controller: albCtrl, decoration: const InputDecoration(labelText: 'New Album Name', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (albCtrl.text.trim().isNotEmpty) _post('/api/albums/create', {'couple_id': coupleId, 'name': albCtrl.text.trim()});
              },
              child: const Text('Create'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Shared Albums (${_albums.length})', style: AppTypography.headlineSmall),
        const SizedBox(height: 6),
        ..._albums.map((a) => Card(child: ListTile(title: Text(a['name'].toString()), subtitle: Text('${(a['photos'] as List? ?? []).length} photos')))),
        const SizedBox(height: 16),
        Text('Chronological Relationship Timeline', style: AppTypography.headlineSmall),
        const SizedBox(height: 8),
        ..._timeline.map((e) => ListTile(
              leading: const Icon(Icons.timeline_rounded),
              title: Text(e['title'].toString()),
              subtitle: Text('${e['date']} • ${e['kind']}'),
            )),
      ],
    );
  }

  Widget _buildLettersTab(String coupleId, String uid) {
    if (!AppConfigService.instance.isFeatureEnabled('love_letters')) {
      return Center(child: Text(AppConfigService.instance.unavailableMessage('love_letters')));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SoulSyncButton(label: 'Compose Love Letter', onPressed: () => _openLetterComposer(coupleId)),
        const SizedBox(height: 12),
        ..._letters.map((l) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RomanticGlassCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(l['title'].toString(), style: AppTypography.titleMedium)),
                        Chip(label: Text(l['status'].toString().toUpperCase(), style: AppTypography.caption)),
                      ],
                    ),
                    Text(l['body'].toString(), style: AppTypography.bodySmall),
                    if (l['status'] == 'scheduled' && l['sender_id'] == uid)
                      TextButton(
                        onPressed: () => _post('/api/letters/cancel', {'letter_id': l['id']}),
                        child: const Text('Cancel Scheduled Delivery'),
                      ),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildCapsulesTab(String coupleId) {
    if (!AppConfigService.instance.isFeatureEnabled('time_capsule')) {
      return Center(child: Text(AppConfigService.instance.unavailableMessage('time_capsule')));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SoulSyncButton(label: 'Create Time Capsule', onPressed: () => _openCapsuleComposer(coupleId)),
        const SizedBox(height: 12),
        ..._capsules.map((c) {
          final unlocked = c['is_unlocked'] == true;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: RomanticGlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text(c['title'].toString(), style: AppTypography.titleMedium)),
                      Icon(unlocked ? Icons.lock_open_rounded : Icons.lock_clock_rounded, color: unlocked ? AppColors.success : AppColors.primary),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (unlocked)
                    Text((c['message'] ?? '').toString(), style: AppTypography.bodyMedium)
                  else
                    Text('Sealed by server until ${c['unlock_at_utc']} (${c['seconds_remaining']}s remaining)', style: AppTypography.caption),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildGiftsTab(String coupleId, String uid) {
    if (!AppConfigService.instance.isFeatureEnabled('virtual_gifts')) {
      return Center(child: Text(AppConfigService.instance.unavailableMessage('virtual_gifts')));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Free Virtual Gift Shop', style: AppTypography.headlineSmall),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8, childAspectRatio: 0.85),
          itemCount: _giftCatalog.length,
          itemBuilder: (_, i) {
            final g = _giftCatalog[i];
            return RomanticGlassCard(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text((g['emoji'] ?? '🎁').toString(), style: const TextStyle(fontSize: 28)),
                  const SizedBox(height: 4),
                  Text(g['name'].toString(), style: AppTypography.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2)),
                    onPressed: () => _post('/api/gifts/send', {'couple_id': coupleId, 'gift_id': g['id'], 'client_request_id': _uuid.v4()}),
                    child: const Text('Send', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Text('Gift History (${_giftHistory.length})', style: AppTypography.headlineSmall),
        ..._giftHistory.map((h) => ListTile(
              leading: Text((h['gift_emoji'] ?? '🎁').toString(), style: const TextStyle(fontSize: 24)),
              title: Text('${h['gift_name']} (${h['sender_id'] == uid ? 'Sent' : 'Received'})'),
              trailing: (h['recipient_id'] == uid && h['is_opened'] != true)
                  ? ElevatedButton(onPressed: () => _post('/api/gifts/open', {'sent_gift_id': h['id']}), child: const Text('Open'))
                  : Text(h['is_opened'] == true ? 'Opened' : 'Delivered', style: AppTypography.caption),
            )),
      ],
    );
  }

  Widget _buildSurprisesAppreciationTab(String coupleId, String uid) {
    final surpTitle = TextEditingController();
    final surpMsg = TextEditingController();
    final appMsg = TextEditingController();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Surprise Box', style: AppTypography.headlineSmall),
        const SizedBox(height: 6),
        TextField(controller: surpTitle, decoration: const InputDecoration(labelText: 'Surprise Title', isDense: true)),
        const SizedBox(height: 6),
        TextField(controller: surpMsg, decoration: const InputDecoration(labelText: 'Surprise Message', isDense: true)),
        const SizedBox(height: 6),
        ElevatedButton(
          onPressed: () {
            if (surpTitle.text.trim().isNotEmpty && surpMsg.text.trim().isNotEmpty) {
              _post('/api/surprises/create', {'couple_id': coupleId, 'title': surpTitle.text.trim(), 'message': surpMsg.text.trim()});
            }
          },
          child: const Text('Send Surprise Box'),
        ),
        ..._surprises.map((s) => Card(
              child: ListTile(
                title: Text(s['title'].toString()),
                subtitle: Text(s['is_opened'] == true ? (s['message'] ?? '').toString() : 'Closed Surprise Box'),
                trailing: (s['recipient_id'] == uid && s['is_opened'] != true)
                    ? ElevatedButton(onPressed: () => _post('/api/surprises/open', {'surprise_id': s['id']}), child: const Text('Open'))
                    : null,
              ),
            )),
        const SizedBox(height: 16),
        Text('Appreciation Box', style: AppTypography.headlineSmall),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: TextField(controller: appMsg, decoration: const InputDecoration(labelText: 'Write an appreciation...', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (appMsg.text.trim().isNotEmpty) _post('/api/appreciations/create', {'couple_id': coupleId, 'message': appMsg.text.trim()});
              },
              child: const Text('Send'),
            ),
          ],
        ),
        ..._appreciations.map((a) => ListTile(
              leading: Text((a['emoji'] ?? '💖').toString(), style: const TextStyle(fontSize: 22)),
              title: Text(a['message'].toString()),
              subtitle: Text('${a['sender_name']} • ${a['category']}'),
            )),
      ],
    );
  }
}
