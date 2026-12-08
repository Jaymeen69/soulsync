import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/services/app_config_service.dart';
import '../../../../core/router/route_names.dart';
import '../../../../shared/widgets/soulsync_button.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'custom_quiz_screen.dart';
import 'game_arcade_screen.dart';
import 'relationship_hub_screen.dart';

class TogetherScreen extends ConsumerStatefulWidget {
  const TogetherScreen({super.key});

  @override
  ConsumerState<TogetherScreen> createState() => _TogetherScreenState();
}

class _TogetherScreenState extends ConsumerState<TogetherScreen> {
  final TextEditingController _answerCtrl = TextEditingController();
  bool _hasAnsweredDaily = false;
  String _userDailyAnswer = '';
  String _dailyQuestionText = 'What is your favorite memory of us traveling together?';

  // Synchronized Focus Timer
  Timer? _timer;
  int _secondsLeft = 25 * 60;
  bool _isTimerRunning = false;
  String _currentActivity = 'Study Together 📚';

  @override
  void initState() {
    super.initState();
    AppConfigService.instance.sync();
    _fetchDailyQuestion();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _answerCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchDailyQuestion() async {
    try {
      final res = await http.get(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/games/questions?game=daily_couple_questions'),
      ).timeout(const Duration(seconds: 25));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final qList = data['questions'] as List<dynamic>?;
        if (qList != null && qList.isNotEmpty) {
          setState(() {
            _dailyQuestionText = qList[0]['q'] as String;
          });
        }
      }
    } catch (_) {}
  }

  void _toggleTimer() {
    if (_isTimerRunning) {
      _timer?.cancel();
      setState(() => _isTimerRunning = false);
    } else {
      setState(() => _isTimerRunning = true);
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_secondsLeft > 0) {
          setState(() => _secondsLeft--);
        } else {
          _timer?.cancel();
          setState(() => _isTimerRunning = false);
        }
      });
    }
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  // Launch Playable Game Modal (7 Games Implementation)
  void _playGame(String gameType, String title, String emoji) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _PlayGameDialog(
        gameType: gameType,
        title: title,
        emoji: emoji,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final partnerName = user?.partnerName ?? 'Partner';

    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(
        title: const Text('Together 🎮'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Daily Couple Question Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6C3EBC), Color(0xFF9C6FE4)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(color: AppColors.primary.withOpacity(0.3), blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'DAILY QUESTION',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.stars_rounded, color: Colors.amber, size: 20),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _dailyQuestionText,
                    style: AppTypography.headlineSmall.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (!_hasAnsweredDaily) ...[
                    TextField(
                      controller: _answerCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.15),
                        hintText: 'Type your answer here...',
                        hintStyle: TextStyle(color: Colors.white.withOpacity(0.6)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SoulSyncButton(
                      label: 'Submit & Unlock Partner Answer 🔓',
                      variant: SoulSyncButtonVariant.secondary,
                      onPressed: () {
                        if (_answerCtrl.text.trim().isNotEmpty) {
                          setState(() {
                            _hasAnsweredDaily = true;
                            _userDailyAnswer = _answerCtrl.text;
                          });
                        }
                      },
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Your Answer:', style: TextStyle(color: Colors.white70, fontSize: 12)),
                          Text(_userDailyAnswer, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                          const Divider(color: Colors.white24, height: 20),
                          Text('$partnerName\'s Answer:', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          const Text(
                            'Waiting for your partner to answer today\'s question.',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontStyle: FontStyle.italic),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Listen Together Music Room Card
            InkWell(
              onTap: () => context.push(RouteNames.music),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF3E1866), Color(0xFFE94057)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFFE94057).withOpacity(0.25), blurRadius: 14, offset: const Offset(0, 6)),
                  ],
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.music_note_rounded, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Listen Together Music Room 🎧', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('Open private synchronized YouTube room with $partnerName', style: TextStyle(color: Colors.white.withOpacity(0.88), fontSize: 11)),
                        ],
                      ),
                    ),
                    const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 28),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Custom Couple Quizzes & Multiplayer Game Arcade
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomQuizScreen())),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.quiz_rounded, color: Colors.white, size: 26),
                          const SizedBox(height: 10),
                          Text('Custom Quizzes', style: AppTypography.titleMedium.copyWith(color: Colors.white)),
                          Text('MCQ, Blanks & T/F', style: AppTypography.caption.copyWith(color: Colors.white70)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GameArcadeScreen())),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: AppColors.romanticGradient,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 26),
                          const SizedBox(height: 10),
                          Text('Game Arcade', style: AppTypography.titleMedium.copyWith(color: Colors.white)),
                          Text('8 Multiplayer Games', style: AppTypography.caption.copyWith(color: Colors.white70)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RelationshipHubScreen())),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.ssSurface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: context.ssBorder),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_month_rounded, color: context.ssPrimary, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Relationship Hub 🏡', style: AppTypography.titleMedium.copyWith(color: context.ssTextPrimary)),
                          Text('Reunions, Bucket List, Calendar, To-Do, Goals, Journal & Wrapped', style: AppTypography.caption.copyWith(color: context.ssTextSecondary)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: context.ssTextSecondary),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Together Mode Live Session Timer
            Text('Together Mode (Synchronized)', style: AppTypography.headlineSmall),
            const SizedBox(height: 4),
            Text('Spend intentional focus and connection time together', style: AppTypography.bodySmall),
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: context.ssSurface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: context.ssBorder),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _currentActivity,
                          style: AppTypography.titleLarge.copyWith(color: context.ssTextPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _isTimerRunning ? context.ssPrimary.withValues(alpha: 0.16) : context.ssSurfaceVariant,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _isTimerRunning ? 'Session Active ⏱️' : 'Idle',
                          style: TextStyle(
                            color: _isTimerRunning ? context.ssPrimary : context.ssTextSecondary,
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _formatTime(_secondsLeft),
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: 48,
                      color: context.ssPrimary,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SoulSyncButton(
                    label: _isTimerRunning ? 'Pause Session' : 'Start Focus Together ⏱️',
                    variant: _isTimerRunning ? SoulSyncButtonVariant.outlined : SoulSyncButtonVariant.primary,
                    onPressed: _toggleTimer,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // 7 Interactive Couple Games (Section 9 Complete Implementation)
            Text('7 Interactive Couple Games', style: AppTypography.headlineSmall),
            const SizedBox(height: 4),
            Text('Multiplayer games with live answer synchronization', style: AppTypography.bodySmall),
            const SizedBox(height: 14),

            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.1,
              children: [
                _GameTile(
                  title: 'Would You Rather',
                  tag: 'Fun Choices',
                  emoji: '🎭',
                  color: AppColors.accent,
                  onTap: () => _playGame('would_you_rather', 'Would You Rather', '🎭'),
                ),
                _GameTile(
                  title: 'Truth or Dare',
                  tag: 'Romantic Dares',
                  emoji: '💋',
                  color: AppColors.pulseLove,
                  onTap: () => _playGame('truth_or_dare', 'Truth or Dare', '💋'),
                ),
                _GameTile(
                  title: 'Guess Partner',
                  tag: 'Mind Reader',
                  emoji: '🔮',
                  color: AppColors.primary,
                  onTap: () => _playGame('guess_your_partner', 'Guess Your Partner', '🔮'),
                ),
                _GameTile(
                  title: 'Couple Quiz',
                  tag: 'Trivia & Love',
                  emoji: '🏆',
                  color: const Color(0xFFFF9B4E),
                  onTap: () => _playGame('couple_quiz', 'Couple Quiz', '🏆'),
                ),
                _GameTile(
                  title: 'How Well Know Me',
                  tag: 'Relationship Test',
                  emoji: '🎯',
                  color: const Color(0xFF34AADC),
                  onTap: () => _playGame('how_well_do_you_know_me', 'How Well Do You Know Me?', '🎯'),
                ),
                _GameTile(
                  title: 'Memory Challenge',
                  tag: 'Nostalgia Test',
                  emoji: '📸',
                  color: const Color(0xFF9C6FE4),
                  onTap: () => _playGame('memory_challenge', 'Memory Challenge', '📸'),
                ),
                _GameTile(
                  title: 'Daily Questions',
                  tag: 'Daily Prompts',
                  emoji: '💬',
                  color: AppColors.success,
                  onTap: () => _playGame('daily_couple_questions', 'Daily Couple Questions', '💬'),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _GameTile extends StatelessWidget {
  const _GameTile({
    required this.title,
    required this.tag,
    required this.emoji,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String tag;
  final String emoji;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.ssSurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 3)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(emoji, style: const TextStyle(fontSize: 24))),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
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

class _PlayGameDialog extends ConsumerStatefulWidget {
  const _PlayGameDialog({
    required this.gameType,
    required this.title,
    required this.emoji,
  });

  final String gameType;
  final String title;
  final String emoji;

  @override
  ConsumerState<_PlayGameDialog> createState() => _PlayGameDialogState();
}

class _PlayGameDialogState extends ConsumerState<_PlayGameDialog> {
  List<Map<String, dynamic>> _questions = [];
  int _currentIndex = 0;
  bool _isLoading = true;
  String? _selectedOption;
  final TextEditingController _customAnsCtrl = TextEditingController();
  bool _isSubmitted = false;

  @override
  void initState() {
    super.initState();
    _loadQuestions();
  }

  @override
  void dispose() {
    _customAnsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadQuestions() async {
    try {
      final res = await http.get(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/games/questions?game=${widget.gameType}'),
      ).timeout(const Duration(seconds: 25));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        _questions = (data['questions'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _submitAnswer(String answer) async {
    final user = ref.read(currentUserProvider);
    final currentQ = _questions[_currentIndex];
    if (user == null || !user.isConnectedToPartner) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connect with your partner first to sync game answers.')),
      );
      return;
    }

    setState(() {
      _selectedOption = answer;
    });

    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/games/session'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'couple_id': user.coupleId,
          'game_type': widget.gameType,
          'user_id': user.id,
          'question_id': currentQ['id'] ?? 'q',
          'answer': answer,
        }),
      );
      if (mounted && (res.statusCode == 200 || res.statusCode == 201)) {
        setState(() => _isSubmitted = true);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to sync answer. Please try again.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Network error while recording answer.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('Loading ${widget.title}...'),
          ],
        ),
      );
    }

    if (_questions.isEmpty) {
      return AlertDialog(
        title: Text('${widget.emoji} ${widget.title}'),
        content: const Text('No questions available right now. Please try again later!'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      );
    }

    final currentQ = _questions[_currentIndex];

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(
        children: [
          Text(widget.emoji, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Round ${_currentIndex + 1} of ${_questions.length}',
              style: TextStyle(color: context.ssTextHint, fontSize: 11, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              currentQ['q'] ?? '',
              style: AppTypography.headlineSmall.copyWith(color: context.ssTextPrimary),
            ),
            const SizedBox(height: 20),

            // Would You Rather 2 Options
            if (widget.gameType == 'would_you_rather') ...[
              _buildOptionButton(currentQ['opt1'] ?? 'Option 1'),
              const SizedBox(height: 10),
              _buildOptionButton(currentQ['opt2'] ?? 'Option 2'),
            ]
            // Multiple options
            else if (currentQ.containsKey('options')) ...[
              ...((currentQ['options'] as List<dynamic>?)?.map((opt) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _buildOptionButton(opt.toString()),
                      )) ??
                  []),
            ]
            // Text or Dare input
            else ...[
              TextField(
                controller: _customAnsCtrl,
                style: TextStyle(color: context.ssTextPrimary),
                decoration: InputDecoration(
                  hintText: 'Enter your answer...',
                  filled: true,
                  fillColor: context.ssSurfaceVariant,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  if (_customAnsCtrl.text.trim().isNotEmpty) {
                    _submitAnswer(_customAnsCtrl.text.trim());
                  }
                },
                child: const Text('Lock In Answer 🔒'),
              ),
            ],

            if (_isSubmitted) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.success.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: AppColors.success, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('Answer recorded and synced with partner! ✨', style: TextStyle(color: AppColors.success, fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (_currentIndex < _questions.length - 1)
          TextButton(
            onPressed: () {
              setState(() {
                _currentIndex++;
                _selectedOption = null;
                _isSubmitted = false;
                _customAnsCtrl.clear();
              });
            },
            child: const Text('Next Question ➡️'),
          )
        else
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Finish Game 🎉'),
          ),
      ],
    );
  }

  Widget _buildOptionButton(String text) {
    final isSel = _selectedOption == text;
    return InkWell(
      onTap: () => _submitAnswer(text),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isSel ? AppColors.primary : context.ssSurfaceVariant,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isSel ? AppColors.primary : context.ssBorder),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isSel ? Colors.white : context.ssTextPrimary,
            fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
