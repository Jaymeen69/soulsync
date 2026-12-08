import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/services/app_config_service.dart';
import '../../../../shared/widgets/romantic_glass_card.dart';
import '../../../../shared/widgets/soulsync_button.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class HelpSupportScreen extends ConsumerStatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  ConsumerState<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends ConsumerState<HelpSupportScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _faqs = [];
  List<Map<String, dynamic>> _tickets = [];
  String _search = '';
  final _subjCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _cat = 'Bug Report';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _subjCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    await AppConfigService.instance.sync();
    setState(() => _loading = true);
    try {
      final faqRes = await http.get(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/faqs?q=${Uri.encodeComponent(_search)}'),
        headers: AuthNotifier.authHeaders(),
      );
      final tktRes = await http.get(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/support/tickets'),
        headers: AuthNotifier.authHeaders(),
      );
      if (!mounted) return;
      setState(() {
        if (faqRes.statusCode == 200) {
          _faqs = (jsonDecode(faqRes.body)['faqs'] as List? ?? []).cast<Map<String, dynamic>>();
        }
        if (tktRes.statusCode == 200) {
          _tickets = (jsonDecode(tktRes.body)['tickets'] as List? ?? []).cast<Map<String, dynamic>>();
        }
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitTicket() async {
    final s = _subjCtrl.text.trim();
    final d = _descCtrl.text.trim();
    if (s.isEmpty || d.isEmpty) return;
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/support/tickets/create'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({
          'subject': s,
          'category': _cat,
          'description': d,
          'app_version': '1.4.0',
          'device_info': 'Flutter Client (Non-sensitive)',
        }),
      );
      if (res.statusCode == 201 && mounted) {
        _subjCtrl.clear();
        _descCtrl.clear();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Support ticket submitted!')));
        _loadData();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!AppConfigService.instance.isFeatureEnabled('help_support')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Help & Support')),
        body: Center(child: Text(AppConfigService.instance.unavailableMessage('help_support'))),
      );
    }
    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(title: const Text('Help & Support')),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: context.ssPrimary))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  decoration: const InputDecoration(hintText: 'Search FAQs...', prefixIcon: Icon(Icons.search_rounded), isDense: true),
                  onChanged: (v) {
                    _search = v;
                    _loadData();
                  },
                ),
                const SizedBox(height: 12),
                Text('Frequently Asked Questions', style: AppTypography.headlineSmall),
                const SizedBox(height: 6),
                ..._faqs.map((f) => Card(
                      child: ExpansionTile(
                        title: Text(f['question'].toString(), style: AppTypography.titleMedium),
                        subtitle: Text(f['category'].toString(), style: AppTypography.caption),
                        children: [Padding(padding: const EdgeInsets.all(14), child: Text(f['answer'].toString()))],
                      ),
                    )),
                const SizedBox(height: 16),
                RomanticGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Contact Support / Report a Bug', style: AppTypography.headlineSmall),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _cat,
                        items: ['Bug Report', 'Account & Pairing', 'Feature Feedback', 'Safety'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                        onChanged: (v) => setState(() => _cat = v ?? 'Bug Report'),
                        decoration: const InputDecoration(labelText: 'Category', isDense: true),
                      ),
                      const SizedBox(height: 8),
                      TextField(controller: _subjCtrl, decoration: const InputDecoration(labelText: 'Subject *', isDense: true)),
                      const SizedBox(height: 8),
                      TextField(controller: _descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Description *')),
                      const SizedBox(height: 10),
                      SoulSyncButton(label: 'Submit Ticket', onPressed: _submitTicket),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text('My Support Tickets (${_tickets.length})', style: AppTypography.headlineSmall),
                ..._tickets.map((t) => Card(
                      child: ListTile(
                        title: Text(t['subject'].toString()),
                        subtitle: Text('${t['category']} • ${t['status']}'),
                      ),
                    )),
              ],
            ),
    );
  }
}
