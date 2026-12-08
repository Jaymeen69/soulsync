import 'dart:async';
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

class RelationshipHubScreen extends ConsumerStatefulWidget {
  const RelationshipHubScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  ConsumerState<RelationshipHubScreen> createState() => _RelationshipHubScreenState();
}

class _RelationshipHubScreenState extends ConsumerState<RelationshipHubScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final Uuid _uuid = const Uuid();
  bool _loading = true;
  Timer? _countdownTick;
  int _countdownSecs = 0;

  List<Map<String, dynamic>> _reunions = [];
  Map<String, dynamic>? _nextCountdown;
  List<Map<String, dynamic>> _bucketItems = [];
  int _bucketPct = 0;
  Map<String, dynamic> _world = {};
  List<Map<String, dynamic>> _calendarEvents = [];
  List<Map<String, dynamic>> _todos = [];
  List<Map<String, dynamic>> _goals = [];
  List<Map<String, dynamic>> _checkins = [];
  List<Map<String, dynamic>> _journals = [];
  List<Map<String, dynamic>> _virtualDates = [];
  Map<String, dynamic> _wrapped = {};

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 8, vsync: this, initialIndex: widget.initialTab.clamp(0, 7));
    _loadAll();
    _countdownTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _countdownSecs > 0) {
        setState(() => _countdownSecs -= 1);
      }
    });
  }

  @override
  void dispose() {
    _countdownTick?.cancel();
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
      final res = await Future.wait([
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/reunions?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/bucket-list?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/our-world?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/calendar?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/todos?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/goals?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/checkins?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/journal?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/virtual-dates?couple_id=$cid'), headers: hdrs),
        http.get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/wrapped?couple_id=$cid&period=monthly'), headers: hdrs),
      ]);
      if (!mounted) return;
      Map<String, dynamic> dec(int i) => res[i].statusCode == 200 ? (jsonDecode(res[i].body) as Map<String, dynamic>) : {};
      final rData = dec(0);
      final bData = dec(1);
      setState(() {
        _reunions = (rData['reunions'] as List? ?? []).cast<Map<String, dynamic>>();
        _nextCountdown = rData['next_countdown'] as Map<String, dynamic>?;
        _countdownSecs = (_nextCountdown?['seconds_remaining'] as int?) ?? 0;
        _bucketItems = (bData['items'] as List? ?? []).cast<Map<String, dynamic>>();
        _bucketPct = (bData['completion_pct'] as int?) ?? 0;
        _world = (dec(2)['world'] as Map<String, dynamic>?) ?? {};
        _calendarEvents = (dec(3)['events'] as List? ?? []).cast<Map<String, dynamic>>();
        _todos = (dec(4)['todos'] as List? ?? []).cast<Map<String, dynamic>>();
        _goals = (dec(5)['goals'] as List? ?? []).cast<Map<String, dynamic>>();
        _checkins = (dec(6)['checkins'] as List? ?? []).cast<Map<String, dynamic>>();
        _journals = (dec(7)['entries'] as List? ?? []).cast<Map<String, dynamic>>();
        _virtualDates = (dec(8)['virtual_dates'] as List? ?? []).cast<Map<String, dynamic>>();
        _wrapped = (dec(9)['wrapped'] as Map<String, dynamic>?) ?? {};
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
        final msg = jsonDecode(res.body)['error'] ?? 'Request failed';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg.toString())));
      } else {
        await _loadAll();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isConnected = user != null && user.isConnectedToPartner;

    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(
        title: const Text('Our Relationship Hub'),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadAll)],
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Reunions ✈️'),
            Tab(text: 'Bucket List 🌟'),
            Tab(text: 'Our World 🏡'),
            Tab(text: 'Calendar 📅'),
            Tab(text: 'To-Do & Goals ✅'),
            Tab(text: 'Check-In & Journal 📔'),
            Tab(text: 'Virtual Dates 🍷'),
            Tab(text: 'Wrapped ✨'),
          ],
        ),
      ),
      body: !isConnected
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Connect with your partner to unlock Reunions, Bucket List, Our Little World, Calendar, Goals & Wrapped.',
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
                    _buildReunionsTab(user.coupleId!, user.id),
                    _buildBucketTab(user.coupleId!),
                    _buildOurWorldTab(user.coupleId!),
                    _buildCalendarTab(user.coupleId!),
                    _buildTodosGoalsTab(user.coupleId!),
                    _buildCheckInJournalTab(user.coupleId!),
                    _buildVirtualDatesTab(user.coupleId!, user.id),
                    _buildWrappedTab(),
                  ],
                ),
    );
  }

  Widget _buildReunionsTab(String cid, String uid) {
    if (!AppConfigService.instance.isFeatureEnabled('reunion_planner')) {
      return Center(child: Text(AppConfigService.instance.unavailableMessage('reunion_planner')));
    }
    final d = _countdownSecs ~/ 86400;
    final h = (_countdownSecs % 86400) ~/ 3600;
    final m = (_countdownSecs % 3600) ~/ 60;
    final s = _countdownSecs % 60;
    final titleCtrl = TextEditingController();
    final locCtrl = TextEditingController();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_nextCountdown != null)
          RomanticGlassCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text('Next Confirmed Reunion', style: AppTypography.caption.copyWith(color: context.ssSecondary)),
                const SizedBox(height: 4),
                Text((_nextCountdown!['plan']?['title'] ?? '').toString(), style: AppTypography.headlineSmall),
                const SizedBox(height: 8),
                Text('${d}d : ${h}h : ${m}m : ${s}s', style: AppTypography.displayMedium.copyWith(color: context.ssPrimary)),
              ],
            ),
          ),
        const SizedBox(height: 12),
        TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Plan Title *', isDense: true)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: TextField(controller: locCtrl, decoration: const InputDecoration(labelText: 'Meeting Location', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (titleCtrl.text.trim().isNotEmpty) {
                  _post('/api/reunions/upsert', {
                    'couple_id': cid,
                    'title': titleCtrl.text.trim(),
                    'location': locCtrl.text.trim(),
                    'meeting_at_utc': DateTime.now().toUtc().add(const Duration(days: 14)).toIso8601String(),
                    'timezone_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
                  });
                }
              },
              child: const Text('Propose +14d'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._reunions.map((r) => Card(
              child: ListTile(
                title: Text(r['title'].toString()),
                subtitle: Text('${r['status']} • ${r['location'] ?? ''}'),
                trailing: (r['status'] == 'pending_confirmation' && r['creator_id'] != uid)
                    ? ElevatedButton(onPressed: () => _post('/api/reunions/respond', {'plan_id': r['id'], 'action': 'confirm'}), child: const Text('Confirm'))
                    : null,
              ),
            )),
      ],
    );
  }

  Widget _buildBucketTab(String cid) {
    if (!AppConfigService.instance.isFeatureEnabled('bucket_list')) {
      return Center(child: Text(AppConfigService.instance.unavailableMessage('bucket_list')));
    }
    final ctrl = TextEditingController();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Bucket List Progress: $_bucketPct%', style: AppTypography.titleLarge.copyWith(color: context.ssPrimary)),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: (_bucketPct / 100).clamp(0.0, 1.0), minHeight: 7, borderRadius: BorderRadius.circular(8)),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Add Dream / Experience', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (ctrl.text.trim().isNotEmpty) _post('/api/bucket-list/upsert', {'couple_id': cid, 'title': ctrl.text.trim()});
              },
              child: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ..._bucketItems.map((b) => CheckboxListTile(
              title: Text(b['title'].toString()),
              subtitle: Text('${b['category'] ?? 'Travel'} • ${b['priority'] ?? 'Medium'}'),
              value: b['completed'] == true,
              onChanged: (_) => _post('/api/bucket-list/toggle', {'id': b['id']}),
            )),
      ],
    );
  }

  Widget _buildOurWorldTab(String cid) {
    final mottoCtrl = TextEditingController(text: (_world['motto'] ?? '').toString());
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        RomanticGlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text((_world['couple_name'] ?? 'Our Little World').toString(), style: AppTypography.headlineMedium.copyWith(color: context.ssPrimary)),
              const SizedBox(height: 4),
              Text((_world['motto'] ?? 'Always & Forever').toString(), style: AppTypography.bodyMedium),
              const SizedBox(height: 10),
              Text('Bucket List: ${_world['bucket_list_pct'] ?? 0}% • Active Goals: ${_world['goals_count'] ?? 0}', style: AppTypography.caption),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: TextField(controller: mottoCtrl, decoration: const InputDecoration(labelText: 'Shared Motto', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(onPressed: () => _post('/api/our-world/customize', {'couple_id': cid, 'motto': mottoCtrl.text.trim()}), child: const Text('Save')),
          ],
        ),
      ],
    );
  }

  Widget _buildCalendarTab(String cid) {
    final evCtrl = TextEditingController();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: TextField(controller: evCtrl, decoration: const InputDecoration(labelText: 'New Calendar Event', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (evCtrl.text.trim().isNotEmpty) {
                  _post('/api/calendar/upsert', {'couple_id': cid, 'title': evCtrl.text.trim(), 'start_date': DateTime.now().toIso8601String().substring(0, 10)});
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._calendarEvents.map((e) => ListTile(
              leading: const Icon(Icons.event_rounded),
              title: Text(e['title'].toString()),
              subtitle: Text('${e['start_date']} • ${e['category']}'),
            )),
      ],
    );
  }

  Widget _buildTodosGoalsTab(String cid) {
    final todoCtrl = TextEditingController();
    final goalCtrl = TextEditingController();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Shared To-Do List', style: AppTypography.headlineSmall),
        Row(
          children: [
            Expanded(child: TextField(controller: todoCtrl, decoration: const InputDecoration(labelText: 'New Task', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (todoCtrl.text.trim().isNotEmpty) {
                  _post('/api/todos/upsert', {'couple_id': cid, 'title': todoCtrl.text.trim(), 'client_request_id': _uuid.v4()});
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
        ..._todos.map((t) => CheckboxListTile(
              title: Text(t['title'].toString()),
              value: t['completed'] == true,
              onChanged: (_) => _post('/api/todos/toggle', {'id': t['id']}),
            )),
        const SizedBox(height: 16),
        Text('Relationship Goals', style: AppTypography.headlineSmall),
        Row(
          children: [
            Expanded(child: TextField(controller: goalCtrl, decoration: const InputDecoration(labelText: 'New Goal', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (goalCtrl.text.trim().isNotEmpty) _post('/api/goals/upsert', {'couple_id': cid, 'title': goalCtrl.text.trim(), 'target_value': 100, 'progress': 0});
              },
              child: const Text('Add'),
            ),
          ],
        ),
        ..._goals.map((g) => ListTile(
              title: Text(g['title'].toString()),
              subtitle: Text('Progress: ${g['completion_pct'] ?? 0}%'),
            )),
      ],
    );
  }

  Widget _buildCheckInJournalTab(String cid) {
    final noteCtrl = TextEditingController();
    final jTitle = TextEditingController();
    final jBody = TextEditingController();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Daily Check-In', style: AppTypography.headlineSmall),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'How was your day?', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () => _post('/api/checkins/submit', {'couple_id': cid, 'mood': 'Grateful', 'note': noteCtrl.text.trim()}),
              child: const Text('Check In'),
            ),
          ],
        ),
        ..._checkins.map((c) => ListTile(title: Text('${c['date']} • ${c['mood']}'), subtitle: Text((c['note'] ?? '').toString()))),
        const SizedBox(height: 16),
        Text('Couple Journal', style: AppTypography.headlineSmall),
        TextField(controller: jTitle, decoration: const InputDecoration(labelText: 'Journal Title', isDense: true)),
        const SizedBox(height: 6),
        TextField(controller: jBody, maxLines: 2, decoration: const InputDecoration(labelText: 'Journal Entry', isDense: true)),
        const SizedBox(height: 6),
        SoulSyncButton(
          label: 'Publish Entry',
          onPressed: () {
            if (jTitle.text.trim().isNotEmpty && jBody.text.trim().isNotEmpty) {
              _post('/api/journal/upsert', {'couple_id': cid, 'title': jTitle.text.trim(), 'body': jBody.text.trim(), 'status': 'published'});
            }
          },
        ),
        ..._journals.map((j) => Card(child: ListTile(title: Text(j['title'].toString()), subtitle: Text(j['body'].toString())))),
      ],
    );
  }

  Widget _buildVirtualDatesTab(String cid, String uid) {
    final tCtrl = TextEditingController();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: TextField(controller: tCtrl, decoration: const InputDecoration(labelText: 'Virtual Date Title', isDense: true))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (tCtrl.text.trim().isNotEmpty) {
                  _post('/api/virtual-dates/upsert', {
                    'couple_id': cid,
                    'title': tCtrl.text.trim(),
                    'category': 'Listen Together',
                    'scheduled_at_utc': DateTime.now().toUtc().add(const Duration(days: 2)).toIso8601String(),
                  });
                }
              },
              child: const Text('Invite'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._virtualDates.map((v) => Card(
              child: ListTile(
                title: Text(v['title'].toString()),
                subtitle: Text('${v['category']} • ${v['status']}'),
                trailing: (v['status'] == 'pending_confirmation' && v['creator_id'] != uid)
                    ? ElevatedButton(onPressed: () => _post('/api/virtual-dates/respond', {'id': v['id'], 'action': 'accept'}), child: const Text('Accept'))
                    : null,
              ),
            )),
      ],
    );
  }

  Widget _buildWrappedTab() {
    final m = (_wrapped['metrics'] as Map<String, dynamic>?) ?? {};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        RomanticGlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Relationship Wrapped (${_wrapped['period'] ?? 'monthly'})', style: AppTypography.headlineSmall.copyWith(color: context.ssPrimary)),
              const SizedBox(height: 10),
              ...m.entries.map((e) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(e.key.replaceAll('_', ' ').toUpperCase(), style: AppTypography.caption),
                        Text('${e.value ?? 'Insufficient data'}', style: AppTypography.titleMedium),
                      ],
                    ),
                  )),
              const SizedBox(height: 8),
              Text((_wrapped['disclaimer'] ?? '').toString(), style: AppTypography.caption.copyWith(color: context.ssTextSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}
