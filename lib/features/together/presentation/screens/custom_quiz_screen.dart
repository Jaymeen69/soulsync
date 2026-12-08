import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/services/app_config_service.dart';
import '../../../../shared/widgets/romantic_glass_card.dart';
import '../../../../shared/widgets/soulsync_button.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class CustomQuizScreen extends ConsumerStatefulWidget {
  const CustomQuizScreen({super.key});

  @override
  ConsumerState<CustomQuizScreen> createState() => _CustomQuizScreenState();
}

class _CustomQuizScreenState extends ConsumerState<CustomQuizScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _drafts = [];
  List<Map<String, dynamic>> _sent = [];
  List<Map<String, dynamic>> _received = [];
  List<Map<String, dynamic>> _attempts = [];
  List<Map<String, dynamic>> _publicQuizzes = [];
  Map<String, dynamic> _stats = {};

  @override
  void initState() {
    super.initState();
    _loadQuizzes();
  }

  Future<void> _loadQuizzes() async {
    await AppConfigService.instance.sync();
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await http
          .get(
            Uri.parse(
              '${AuthNotifier.apiBaseUrl}/api/quizzes?couple_id=${Uri.encodeComponent(user.coupleId!)}',
            ),
            headers: AuthNotifier.authHeaders(),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && mounted) {
        final d = jsonDecode(res.body) as Map<String, dynamic>;
        setState(() {
          _drafts = (d['drafts'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
          _sent = (d['sent'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
          _received = (d['received'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
          _attempts = (d['attempts'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
          _stats = (d['stats'] as Map<String, dynamic>?) ?? {};
        });
      }
      if (AppConfigService.instance.isFeatureEnabled('public_quizzes')) {
        final pubRes = await http
            .get(Uri.parse('${AuthNotifier.apiBaseUrl}/api/public-quizzes'), headers: AuthNotifier.authHeaders())
            .timeout(const Duration(seconds: 15));
        if (pubRes.statusCode == 200 && mounted) {
          final pd = jsonDecode(pubRes.body) as Map<String, dynamic>;
          setState(() {
            _publicQuizzes = (pd['quizzes'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
          });
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _duplicateQuiz(String quizId) async {
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/quizzes/duplicate'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'quiz_id': quizId}),
      );
      if (res.statusCode == 201) {
        await _loadQuizzes();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Quiz duplicated to My Drafts.')),
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _cancelQuiz(String quizId) async {
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/quizzes/cancel'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'quiz_id': quizId}),
      );
      if (res.statusCode == 200) await _loadQuizzes();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isConnected = user != null && user.isConnectedToPartner;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: context.ssBg,
        appBar: AppBar(
          title: const Text('Custom Couple Quizzes'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loadQuizzes,
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Received'),
              Tab(text: 'Drafts'),
              Tab(text: 'Sent'),
              Tab(text: 'Results'),
            ],
          ),
        ),
        floatingActionButton: isConnected
            ? FloatingActionButton.extended(
                backgroundColor: context.ssPrimary,
                foregroundColor: context.ssOnPrimary,
                onPressed: () async {
                  final saved = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _QuizBuilderScreen(coupleId: user.coupleId!),
                    ),
                  );
                  if (saved == true) _loadQuizzes();
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create Quiz'),
              )
            : null,
        body: !AppConfigService.instance.isFeatureEnabled('custom_quizzes')
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    AppConfigService.instance.unavailableMessage('custom_quizzes'),
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary),
                  ),
                ),
              )
            : !isConnected
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Connect with your partner to create and exchange personalized quizzes.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary),
                  ),
                ),
              )
            : _loading
                ? Center(child: CircularProgressIndicator(color: context.ssPrimary))
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: RomanticGlassCard(
                          padding: const EdgeInsets.all(14),
                          borderRadius: 18,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _StatChip('Completed', '${_stats['completed_quizzes'] ?? 0}'),
                              _StatChip('Avg Score', '${_stats['average_score'] ?? 0}%'),
                              _StatChip('Best Score', '${_stats['highest_score'] ?? 0}%'),
                            ],
                          ),
                        ),
                      ),
                      if (_publicQuizzes.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          child: Row(
                            children: [
                              Icon(Icons.public_rounded, size: 16, color: context.ssSecondary),
                              const SizedBox(width: 6),
                              Text(
                                '${_publicQuizzes.length} Curated Public Quiz${_publicQuizzes.length == 1 ? '' : 'zes'} available',
                                style: AppTypography.caption.copyWith(color: context.ssSecondary, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _buildReceivedList(user.id),
                            _buildDraftsList(user.coupleId!),
                            _buildSentList(),
                            _buildResultsList(user.id),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildReceivedList(String userId) {
    if (_received.isEmpty) {
      return Center(
        child: Text(
          'No quizzes received from your partner yet.',
          style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _received.length,
      itemBuilder: (_, i) {
        final q = _received[i];
        final isDone = q['status'] == 'completed';
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: RomanticGlassCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(q['title'] ?? 'Quiz', style: AppTypography.headlineSmall.copyWith(color: context.ssTextPrimary)),
                if ((q['description'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(q['description'].toString(), style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary)),
                ],
                const SizedBox(height: 8),
                Text(
                  'From ${q['creator_name']} • ${(q['questions'] as List? ?? []).length} questions',
                  style: AppTypography.caption.copyWith(color: context.ssTextHint),
                ),
                const SizedBox(height: 12),
                SoulSyncButton(
                  label: isDone ? 'View Result' : 'Answer Quiz',
                  variant: isDone ? SoulSyncButtonVariant.outlined : SoulSyncButtonVariant.primary,
                  onPressed: () async {
                    if (isDone) {
                      final att = _attempts.firstWhere((a) => a['quiz_id'] == q['id'], orElse: () => {});
                      if (att.isNotEmpty) {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _QuizResultScreen(attempt: att, isCreator: false),
                          ),
                        );
                        _loadQuizzes();
                      }
                    } else {
                      final done = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => _QuizTakeScreen(quiz: q)),
                      );
                      if (done == true) _loadQuizzes();
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDraftsList(String coupleId) {
    if (_drafts.isEmpty) {
      return Center(
        child: Text('No saved drafts. Tap Create Quiz to start!', style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _drafts.length,
      itemBuilder: (_, i) {
        final q = _drafts[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            title: Text(q['title'] ?? 'Untitled Draft'),
            subtitle: Text('${(q['questions'] as List? ?? []).length} questions'),
            trailing: const Icon(Icons.edit_rounded),
            onTap: () async {
              final saved = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => _QuizBuilderScreen(coupleId: coupleId, existingDraft: q),
                ),
              );
              if (saved == true) _loadQuizzes();
            },
          ),
        );
      },
    );
  }

  Widget _buildSentList() {
    if (_sent.isEmpty) {
      return Center(
        child: Text('You have not sent any quizzes yet.', style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _sent.length,
      itemBuilder: (_, i) {
        final q = _sent[i];
        final st = q['status'] ?? 'published';
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            title: Text(q['title'] ?? 'Quiz'),
            subtitle: Text('Status: ${st.toString().toUpperCase()}'),
            trailing: PopupMenuButton<String>(
              onSelected: (val) {
                if (val == 'dup') _duplicateQuiz(q['id'].toString());
                if (val == 'cancel') _cancelQuiz(q['id'].toString());
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'dup', child: Text('Duplicate as New Draft')),
                if (st == 'published') const PopupMenuItem(value: 'cancel', child: Text('Cancel Quiz')),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildResultsList(String userId) {
    if (_attempts.isEmpty) {
      return Center(
        child: Text('No completed quiz results yet.', style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _attempts.length,
      itemBuilder: (_, i) {
        final att = _attempts[i];
        final dt = DateTime.tryParse(att['submitted_at']?.toString() ?? '')?.toLocal();
        final isCreator = att['creator_id'] == userId;
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: context.ssPrimary.withValues(alpha: 0.16),
              child: Text('${att['percentage'] ?? 0}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: context.ssPrimary)),
            ),
            title: Text(att['quiz_title'] ?? 'Quiz'),
            subtitle: Text(
              '${att['respondent_name']} • ${att['correct_count']}/${att['total_questions']} correct${dt != null ? ' • ${DateFormat('MMM d').format(dt)}' : ''}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => _QuizResultScreen(attempt: att, isCreator: isCreator)),
              );
              _loadQuizzes();
            },
          ),
        );
      },
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: AppTypography.headlineSmall.copyWith(color: context.ssPrimary)),
        Text(label, style: AppTypography.caption.copyWith(color: context.ssTextSecondary)),
      ],
    );
  }
}

class _QuizBuilderScreen extends StatefulWidget {
  const _QuizBuilderScreen({required this.coupleId, this.existingDraft});
  final String coupleId;
  final Map<String, dynamic>? existingDraft;

  @override
  State<_QuizBuilderScreen> createState() => _QuizBuilderScreenState();
}

class _QuizBuilderScreenState extends State<_QuizBuilderScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final List<Map<String, dynamic>> _questions = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existingDraft;
    if (ex != null) {
      _titleCtrl.text = (ex['title'] ?? '').toString();
      _descCtrl.text = (ex['description'] ?? '').toString();
      for (final q in (ex['questions'] as List? ?? [])) {
        _questions.add(Map<String, dynamic>.from(q as Map));
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _addOrEditQuestion({int? editIndex}) async {
    final initial = editIndex != null ? _questions[editIndex] : null;
    String qType = (initial?['type'] ?? 'mcq').toString();
    final qTextCtrl = TextEditingController(text: (initial?['text'] ?? '').toString());
    final hintCtrl = TextEditingController(text: (initial?['hint'] ?? '').toString());
    final expCtrl = TextEditingController(text: (initial?['explanation'] ?? '').toString());
    final blankAnsCtrl = TextEditingController(text: (initial?['correct_answer'] ?? '').toString());
    final altAnsCtrl = TextEditingController(
      text: ((initial?['alternatives'] as List?) ?? []).join(', '),
    );
    final optCtrls = List.generate(
      4,
      (i) {
        final opts = (initial?['options'] as List?) ?? [];
        return TextEditingController(text: i < opts.length ? opts[i].toString() : '');
      },
    );
    int mcqCorrectIdx = (initial?['correct_index'] as int?) ?? 0;
    String tfAns = (initial?['correct_answer']?.toString() == 'False') ? 'False' : 'True';

    final res = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ssSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(editIndex == null ? 'Add Question' : 'Edit Question', style: AppTypography.headlineSmall),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: qType,
                  decoration: const InputDecoration(labelText: 'Question Type *'),
                  items: const [
                    DropdownMenuItem(value: 'mcq', child: Text('Multiple Choice (MCQ)')),
                    DropdownMenuItem(value: 'fill_blank', child: Text('Fill in the Blank')),
                    DropdownMenuItem(value: 'true_false', child: Text('True or False')),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => qType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: qTextCtrl,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Question *',
                    hintText: qType == 'fill_blank' ? 'e.g. My favourite chocolate is ______.' : 'Enter your question',
                  ),
                ),
                if (qType == 'mcq') ...[
                  const SizedBox(height: 8),
                  ...List.generate(4, (i) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Radio<int>(
                          value: i,
                          groupValue: mcqCorrectIdx,
                          onChanged: (v) => setModalState(() => mcqCorrectIdx = v ?? 0),
                        ),
                      Expanded(
                          child: TextField(
                            controller: optCtrls[i],
                            maxLength: 200,
                            decoration: InputDecoration(
                              labelText: 'Option ${i + 1}${i < 2 ? ' *' : ' (Optional)'}',
                              counterText: '',
                            ),
                          ),
                        ),
                      ],
                    ),
                  )),
                ] else if (qType == 'fill_blank') ...[
                  TextField(
                    controller: blankAnsCtrl,
                    maxLength: 200,
                    decoration: const InputDecoration(labelText: 'Correct Answer * (Unicode/Hindi/Gujarati/English)'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: altAnsCtrl,
                    decoration: const InputDecoration(labelText: 'Alternative Answers (comma separated, Optional)'),
                  ),
                ] else ...[
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('True'),
                        selected: tfAns == 'True',
                        onSelected: (_) => setModalState(() => tfAns = 'True'),
                      ),
                      const SizedBox(width: 10),
                      ChoiceChip(
                        label: const Text('False'),
                        selected: tfAns == 'False',
                        onSelected: (_) => setModalState(() => tfAns = 'False'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: hintCtrl,
                  maxLength: 250,
                  decoration: const InputDecoration(labelText: 'Hint (Optional)'),
                ),
                TextField(
                  controller: expCtrl,
                  decoration: const InputDecoration(labelText: 'Explanation (Optional)'),
                ),
                const SizedBox(height: 14),
                SoulSyncButton(
                  label: 'Save Question',
                  onPressed: () {
                    final map = <String, dynamic>{
                      'id': initial?['id'] ?? 'q_${DateTime.now().millisecondsSinceEpoch}',
                      'type': qType,
                      'text': qTextCtrl.text.trim(),
                      'hint': hintCtrl.text.trim(),
                      'explanation': expCtrl.text.trim(),
                    };
                    if (qType == 'mcq') {
                      final opts = optCtrls.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();
                      map['options'] = opts;
                      map['correct_index'] = mcqCorrectIdx.clamp(0, opts.isEmpty ? 0 : opts.length - 1);
                    } else if (qType == 'fill_blank') {
                      map['correct_answer'] = blankAnsCtrl.text.trim();
                      map['alternatives'] = altAnsCtrl.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
                    } else {
                      map['correct_answer'] = tfAns;
                    }
                    Navigator.pop(ctx, map);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );

    qTextCtrl.dispose();
    hintCtrl.dispose();
    expCtrl.dispose();
    blankAnsCtrl.dispose();
    altAnsCtrl.dispose();
    for (final c in optCtrls) {
      c.dispose();
    }

    if (res != null && mounted) {
      setState(() {
        if (editIndex != null) {
          _questions[editIndex] = res;
        } else {
          _questions.add(res);
        }
      });
    }
  }

  Future<void> _saveQuiz(String action) async {
    setState(() => _saving = true);
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/quizzes'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({
          'quiz_id': widget.existingDraft?['id'],
          'couple_id': widget.coupleId,
          'title': _titleCtrl.text.trim(),
          'description': _descCtrl.text.trim(),
          'action': action,
          'questions': _questions,
        }),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        if (mounted) Navigator.pop(context, true);
      } else {
        final err = jsonDecode(res.body)['error'] ?? 'Could not save quiz.';
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err.toString())));
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(title: const Text('Quiz Builder')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _titleCtrl,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Quiz Title *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _descCtrl,
              decoration: const InputDecoration(labelText: 'Description (Optional)'),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Questions (${_questions.length}/50)', style: AppTypography.titleMedium),
                OutlinedButton.icon(
                  onPressed: _questions.length >= 50 ? null : () => _addOrEditQuestion(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Question'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ReorderableListView.builder(
                itemCount: _questions.length,
                onReorder: (oldIdx, newIdx) {
                  setState(() {
                    if (newIdx > oldIdx) newIdx--;
                    final item = _questions.removeAt(oldIdx);
                    _questions.insert(newIdx, item);
                  });
                },
                itemBuilder: (_, i) {
                  final q = _questions[i];
                  return Card(
                    key: ValueKey(q['id'] ?? i),
                    child: ListTile(
                      leading: const Icon(Icons.drag_handle_rounded),
                      title: Text(q['text']?.toString().isNotEmpty == true ? q['text'].toString() : 'Untitled Question'),
                      subtitle: Text(q['type'].toString().toUpperCase()),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(icon: const Icon(Icons.edit_rounded), onPressed: () => _addOrEditQuestion(editIndex: i)),
                          IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: () => setState(() => _questions.removeAt(i))),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SoulSyncButton(
                    label: 'Save Draft',
                    variant: SoulSyncButtonVariant.outlined,
                    isLoading: _saving,
                    onPressed: () => _saveQuiz('draft'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SoulSyncButton(
                    label: 'Send to Partner',
                    isLoading: _saving,
                    onPressed: () => _saveQuiz('publish'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuizTakeScreen extends StatefulWidget {
  const _QuizTakeScreen({required this.quiz});
  final Map<String, dynamic> quiz;

  @override
  State<_QuizTakeScreen> createState() => _QuizTakeScreenState();
}

class _QuizTakeScreenState extends State<_QuizTakeScreen> {
  int _idx = 0;
  final Map<String, String> _answers = {};
  final Set<String> _hintsUsed = {};
  final TextEditingController _blankCtrl = TextEditingController();
  late final DateTime _startedAt;
  bool _submitting = false;

  List<Map<String, dynamic>> get _questions =>
      (widget.quiz['questions'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();

  @override
  void initState() {
    super.initState();
    _startedAt = DateTime.now();
    final prog = widget.quiz['draft_progress'] as Map<String, dynamic>?;
    if (prog != null) {
      (prog['answers'] as Map? ?? {}).forEach((k, v) => _answers[k.toString()] = v.toString());
      for (final h in (prog['hints_used'] as List? ?? [])) {
        _hintsUsed.add(h.toString());
      }
    }
    _syncBlankCtrl();
  }

  @override
  void dispose() {
    _blankCtrl.dispose();
    super.dispose();
  }

  void _syncBlankCtrl() {
    if (_questions.isEmpty) return;
    final qid = _questions[_idx]['id'].toString();
    _blankCtrl.text = _answers[qid] ?? '';
  }

  Future<void> _saveProgress() async {
    try {
      await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/quizzes/progress'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({
          'quiz_id': widget.quiz['id'],
          'answers': _answers,
          'hints_used': _hintsUsed.toList(),
        }),
      );
    } catch (_) {}
  }

  Future<void> _submitQuiz() async {
    setState(() => _submitting = true);
    try {
      final elapsed = DateTime.now().difference(_startedAt).inSeconds;
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/quizzes/submit'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({
          'quiz_id': widget.quiz['id'],
          'answers': _answers,
          'hints_used': _hintsUsed.toList(),
          'completion_seconds': elapsed,
        }),
      );
      if (res.statusCode == 200 && mounted) {
        final att = jsonDecode(res.body)['attempt'] as Map<String, dynamic>;
        await Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => _QuizResultScreen(attempt: att, isCreator: false)),
        );
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_questions.isEmpty) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('No questions.')));
    }
    final q = _questions[_idx];
    final qid = q['id'].toString();
    final qType = q['type'].toString();
    final hasHint = q['has_hint'] == true && (q['hint'] ?? '').toString().isNotEmpty;
    final hintShown = _hintsUsed.contains(qid);

    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(
        title: Text('${widget.quiz['title']} (${_idx + 1}/${_questions.length})'),
        actions: [
          TextButton(
            onPressed: () async {
              await _saveProgress();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Progress saved.')));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(value: (_idx + 1) / _questions.length),
            const SizedBox(height: 20),
            RomanticGlassCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(q['text']?.toString() ?? '', style: AppTypography.headlineSmall.copyWith(color: context.ssTextPrimary)),
                  const SizedBox(height: 16),
                  if (qType == 'mcq')
                    ...((q['options'] as List? ?? []).map((opt) {
                      final val = opt.toString();
                      final sel = _answers[qid] == val;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: sel ? context.ssPrimary : context.ssBorder),
                          ),
                          tileColor: sel ? context.ssPrimary.withValues(alpha: 0.14) : null,
                          title: Text(val),
                          trailing: sel ? Icon(Icons.check_circle_rounded, color: context.ssPrimary) : null,
                          onTap: () => setState(() => _answers[qid] = val),
                        ),
                      );
                    }))
                  else if (qType == 'true_false')
                    Row(
                      children: ['True', 'False'].map((v) {
                        final sel = _answers[qid] == v;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: ChoiceChip(
                              label: Center(child: Text(v)),
                              selected: sel,
                              onSelected: (_) => setState(() => _answers[qid] = v),
                            ),
                          ),
                        );
                      }).toList(),
                    )
                  else
                    TextField(
                      controller: _blankCtrl,
                      onChanged: (v) => _answers[qid] = v,
                      decoration: const InputDecoration(labelText: 'Your Answer'),
                    ),
                  if (hasHint) ...[
                    const SizedBox(height: 12),
                    if (!hintShown)
                      TextButton.icon(
                        onPressed: () => setState(() => _hintsUsed.add(qid)),
                        icon: const Icon(Icons.lightbulb_outline_rounded),
                        label: const Text('Show Hint'),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: context.ssSurfaceHigh,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('Hint: ${q['hint']}', style: AppTypography.bodySmall),
                      ),
                  ],
                ],
              ),
            ),
            const Spacer(),
            Row(
              children: [
                if (_idx > 0)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() {
                        _idx--;
                        _syncBlankCtrl();
                      }),
                      child: const Text('Previous'),
                    ),
                  ),
                if (_idx > 0) const SizedBox(width: 10),
                Expanded(
                  child: _idx < _questions.length - 1
                      ? SoulSyncButton(
                          label: (_answers[qid] ?? '').isEmpty ? 'Skip / Next' : 'Next',
                          onPressed: () => setState(() {
                            _idx++;
                            _syncBlankCtrl();
                          }),
                        )
                      : SoulSyncButton(
                          label: 'Submit Quiz',
                          isLoading: _submitting,
                          onPressed: _submitQuiz,
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuizResultScreen extends StatefulWidget {
  const _QuizResultScreen({required this.attempt, required this.isCreator});
  final Map<String, dynamic> attempt;
  final bool isCreator;

  @override
  State<_QuizResultScreen> createState() => _QuizResultScreenState();
}

class _QuizResultScreenState extends State<_QuizResultScreen> {
  late Map<String, dynamic> _attempt;

  @override
  void initState() {
    super.initState();
    _attempt = Map<String, dynamic>.from(widget.attempt);
  }

  Future<void> _approveAnswer(String questionId) async {
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/quizzes/review-answer'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({
          'quiz_id': _attempt['quiz_id'],
          'question_id': questionId,
          'approve': true,
        }),
      );
      if (res.statusCode == 200 && mounted) {
        setState(() => _attempt = jsonDecode(res.body)['attempt'] as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final details = (_attempt['details'] as List? ?? []).cast<Map<String, dynamic>>();
    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(title: Text(_attempt['quiz_title']?.toString() ?? 'Quiz Results')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          RomanticGlassCard(
            child: Column(
              children: [
                Text('${_attempt['percentage'] ?? 0}%', style: AppTypography.displayLarge.copyWith(color: context.ssPrimary)),
                const SizedBox(height: 6),
                Text(
                  '${_attempt['correct_count'] ?? 0} Correct • ${_attempt['incorrect_count'] ?? 0} Incorrect • ${_attempt['skipped_count'] ?? 0} Skipped',
                  style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Hints Used: ${_attempt['hints_used_count'] ?? 0} • Time: ${_attempt['completion_seconds'] ?? 0}s',
                  style: AppTypography.caption.copyWith(color: context.ssTextHint),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ...details.map((d) {
            final st = d['status']?.toString() ?? 'incorrect';
            final canApprove = widget.isCreator && d['type'] == 'fill_blank' && st == 'incorrect' && d['partner_answer'] != null;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d['text']?.toString() ?? '', style: AppTypography.titleMedium),
                    const SizedBox(height: 6),
                    Text('Submitted: ${d['partner_answer'] ?? 'Skipped'}', style: AppTypography.bodySmall),
                    Text('Correct: ${d['correct_answer'] ?? ''}', style: AppTypography.bodySmall.copyWith(color: AppColors.success)),
                    if ((d['explanation'] ?? '').toString().isNotEmpty)
                      Text('Note: ${d['explanation']}', style: AppTypography.caption.copyWith(color: context.ssTextSecondary)),
                    if (canApprove)
                      TextButton(
                        onPressed: () => _approveAnswer(d['question_id'].toString()),
                        child: const Text('Approve Partner Answer & Update Score'),
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
