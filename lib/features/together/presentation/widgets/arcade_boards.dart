import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';

typedef ArcadeMoveCallback = Future<void> Function(Map<String, dynamic> move, {int? expectedVersion});

/// Cooperative drag-and-drop Jigsaw Puzzle with difficulty levels, timer, and completion animation.
class JigsawBoardWidget extends StatefulWidget {
  const JigsawBoardWidget({
    super.key,
    required this.state,
    required this.session,
    required this.uid,
    required this.onMove,
  });

  final Map<String, dynamic> state;
  final Map<String, dynamic> session;
  final String uid;
  final ArcadeMoveCallback onMove;

  @override
  State<JigsawBoardWidget> createState() => _JigsawBoardWidgetState();
}

class _JigsawBoardWidgetState extends State<JigsawBoardWidget> {
  Timer? _tick;
  int _elapsedSec = 0;

  @override
  void initState() {
    super.initState();
    _syncElapsed();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.session['status'] == 'active') {
        _syncElapsed();
      }
    });
  }

  @override
  void didUpdateWidget(covariant JigsawBoardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncElapsed();
  }

  void _syncElapsed() {
    final compSec = widget.state['completion_seconds'] as int?;
    if (widget.session['status'] == 'completed' && compSec != null && compSec > 0) {
      setState(() => _elapsedSec = compSec);
      return;
    }
    final startedStr = (widget.state['started_at'] ?? widget.session['created_at'])?.toString();
    final dt = startedStr != null ? DateTime.tryParse(startedStr) : null;
    if (dt != null) {
      setState(() => _elapsedSec = DateTime.now().toUtc().difference(dt.toUtc()).inSeconds.clamp(0, 99999));
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = (widget.state['grid_size'] as int?) ?? 3;
    final placed = (widget.state['placed'] as List? ?? List.filled(size * size, false)).cast<bool>();
    final order = (widget.state['shuffled_order'] as List? ?? List.generate(size * size, (i) => i)).cast<int>();
    final pct = (widget.state['completion_pct'] as num?)?.toInt() ?? 0;
    final version = (widget.session['version'] as int?) ?? 1;
    final contribs = (widget.state['contributions'] as Map? ?? {});
    final myCount = contribs[widget.uid] ?? 0;
    final isDone = widget.session['status'] == 'completed';
    final unplaced = order.where((idx) => idx < placed.length && !placed[idx]).toList();

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Difficulty: ${size}x$size • $pct%',
                style: AppTypography.titleMedium.copyWith(color: context.ssPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Time: ${_elapsedSec}s • Yours: $myCount',
              style: AppTypography.caption.copyWith(color: context.ssTextSecondary),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: (pct / 100).clamp(0.0, 1.0),
          minHeight: 7,
          borderRadius: BorderRadius.circular(8),
          backgroundColor: context.ssSurfaceHigh,
          color: AppColors.success,
        ),
        const SizedBox(height: 10),
        if (isDone)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.8, end: 1.0),
            duration: const Duration(milliseconds: 500),
            curve: Curves.elasticOut,
            builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                gradient: AppColors.romanticGradient,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Puzzle Completed Together in ${_elapsedSec}s!',
                textAlign: TextAlign.center,
                style: AppTypography.titleMedium.copyWith(color: Colors.white),
              ),
            ),
          ),
        Expanded(
          flex: 3,
          child: AspectRatio(
            aspectRatio: 1,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: size,
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
              ),
              itemCount: placed.length,
              itemBuilder: (_, slotIdx) {
                final isPlaced = placed[slotIdx];
                return DragTarget<int>(
                  onWillAcceptWithDetails: (details) => !isPlaced && details.data == slotIdx,
                  onAcceptWithDetails: (details) {
                    widget.onMove({'piece_index': details.data}, expectedVersion: version);
                  },
                  builder: (ctx, candidates, rejected) {
                    final hovering = candidates.isNotEmpty;
                    final row = slotIdx ~/ size;
                    final col = slotIdx % size;
                    final hueColor = Color.lerp(
                      AppColors.primary,
                      AppColors.secondaryDark,
                      (row + col) / ((size - 1) * 2).clamp(1, 10),
                    )!;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      decoration: BoxDecoration(
                        color: isPlaced
                            ? hueColor.withValues(alpha: 0.85)
                            : (hovering ? AppColors.success.withValues(alpha: 0.25) : context.ssSurface),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: hovering
                              ? AppColors.success
                              : (isPlaced ? Colors.white.withValues(alpha: 0.5) : context.ssBorder),
                          width: hovering ? 2 : 1,
                        ),
                      ),
                      child: Center(
                        child: isPlaced
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.extension_rounded, color: Colors.white, size: 20),
                                  Text(
                                    '#${slotIdx + 1}',
                                    style: AppTypography.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              )
                            : Text(
                                'Slot ${slotIdx + 1}',
                                style: AppTypography.caption.copyWith(color: context.ssTextSecondary),
                              ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (!isDone) ...[
          Text(
            'Drag a puzzle piece onto its matching slot',
            style: AppTypography.caption.copyWith(color: context.ssTextSecondary),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 68,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: unplaced.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final pieceIdx = unplaced[i];
                final chip = Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(color: AppColors.primary.withValues(alpha: 0.25), blurRadius: 6, offset: const Offset(0, 3)),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.extension_rounded, color: Colors.white, size: 20),
                      Text('#${pieceIdx + 1}', style: AppTypography.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                    ],
                  ),
                );
                return Draggable<int>(
                  data: pieceIdx,
                  feedback: Material(color: Colors.transparent, child: Opacity(opacity: 0.9, child: chip)),
                  childWhenDragging: Opacity(opacity: 0.3, child: chip),
                  child: chip,
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Interactive Draw & Guess canvas with color picker, brush sizes, eraser, undo, clear, timer & incremental stroke batching.
class DrawAndGuessWidget extends StatefulWidget {
  const DrawAndGuessWidget({
    super.key,
    required this.state,
    required this.uid,
    required this.onMove,
  });

  final Map<String, dynamic> state;
  final String uid;
  final ArcadeMoveCallback onMove;

  @override
  State<DrawAndGuessWidget> createState() => _DrawAndGuessWidgetState();
}

class _DrawAndGuessWidgetState extends State<DrawAndGuessWidget> {
  final _wordCtrl = TextEditingController();
  final _hintCtrl = TextEditingController();
  final _guessCtrl = TextEditingController();

  final List<Map<String, dynamic>> _pendingBatch = [];
  List<Offset> _activePoints = [];
  Color _selectedColor = const Color(0xFF1F1B24);
  double _brushWidth = 4.0;
  bool _isEraser = false;
  Timer? _batchTimer;
  Timer? _countdownTimer;
  int _remainingSec = 90;

  static const List<Color> _palette = [
    Color(0xFF1F1B24),
    Color(0xFFE91E63),
    Color(0xFF7B2CBF),
    Color(0xFF1E88E5),
    Color(0xFF2E7D32),
    Color(0xFFF57C00),
  ];

  @override
  void initState() {
    super.initState();
    _syncTimer();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _syncTimer();
    });
    _batchTimer = Timer.periodic(const Duration(milliseconds: 320), (_) => _flushBatch());
  }

  void _syncTimer() {
    final startedStr = widget.state['round_started_at']?.toString();
    final dur = (widget.state['round_duration_sec'] as int?) ?? 90;
    if (startedStr == null || startedStr.isEmpty) {
      if (_remainingSec != dur) setState(() => _remainingSec = dur);
      return;
    }
    final dt = DateTime.tryParse(startedStr);
    if (dt != null) {
      final elapsed = DateTime.now().toUtc().difference(dt.toUtc()).inSeconds;
      final left = (dur - elapsed).clamp(0, dur);
      setState(() => _remainingSec = left);
      if (left == 0 && widget.state['drawer'] == widget.uid) {
        widget.onMove({'op': 'timeout_round'});
      }
    }
  }

  Future<void> _flushBatch() async {
    if (_pendingBatch.isEmpty) return;
    final batch = List<Map<String, dynamic>>.from(_pendingBatch);
    _pendingBatch.clear();
    await widget.onMove({'op': 'strokes_batch', 'strokes': batch});
  }

  @override
  void dispose() {
    _batchTimer?.cancel();
    _countdownTimer?.cancel();
    _wordCtrl.dispose();
    _hintCtrl.dispose();
    _guessCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDrawer = widget.state['drawer'] == widget.uid;
    final hasWord = isDrawer
        ? (widget.state['word'] ?? '').toString().isNotEmpty
        : widget.state['has_word'] == true;
    final strokes = (widget.state['strokes'] as List? ?? []).cast<Map<String, dynamic>>();
    final guesses = (widget.state['guesses'] as List? ?? []).cast<Map<String, dynamic>>();
    final scores = (widget.state['scores'] as Map? ?? {});

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                isDrawer ? 'Draw (Round ${widget.state['round'] ?? 1})' : 'Guess (Round ${widget.state['round'] ?? 1})',
                style: AppTypography.titleMedium.copyWith(color: context.ssPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _remainingSec <= 15 ? AppColors.error.withValues(alpha: 0.15) : context.ssSurfaceHigh,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '⏱ ${_remainingSec}s • Scores: ${scores.values.join(' - ')}',
                style: AppTypography.caption.copyWith(
                  color: _remainingSec <= 15 ? AppColors.error : context.ssTextPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (isDrawer && !hasWord) ...[
          TextField(
            controller: _wordCtrl,
            decoration: const InputDecoration(labelText: 'Secret Word to Draw', isDense: true),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _hintCtrl,
                  decoration: const InputDecoration(labelText: 'Optional Hint', isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () => widget.onMove({'op': 'set_word', 'word': _wordCtrl.text, 'hint': _hintCtrl.text}),
                child: const Text('Start'),
              ),
            ],
          ),
        ] else ...[
          if (isDrawer)
            Text('Secret Word: ${widget.state['word']}', style: AppTypography.titleMedium)
          else if ((widget.state['hint'] ?? '').toString().isNotEmpty)
            Text('Hint: ${widget.state['hint']}', style: AppTypography.bodySmall.copyWith(color: context.ssSecondary)),
          const SizedBox(height: 6),
          Expanded(
            child: LayoutBuilder(
              builder: (ctx, box) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.ssBorder),
                    ),
                    child: GestureDetector(
                      onPanStart: isDrawer
                          ? (d) => setState(() => _activePoints = [d.localPosition])
                          : null,
                      onPanUpdate: isDrawer
                          ? (d) => setState(() => _activePoints.add(d.localPosition))
                          : null,
                      onPanEnd: isDrawer
                          ? (_) {
                              if (_activePoints.isNotEmpty && box.maxWidth > 0 && box.maxHeight > 0) {
                                final normPts = _activePoints
                                    .map((p) => {
                                          'x': (p.dx / box.maxWidth).clamp(0.0, 1.0),
                                          'y': (p.dy / box.maxHeight).clamp(0.0, 1.0),
                                        })
                                    .toList();
                                final col = _isEraser ? 0xFFFFFFFF : _selectedColor.toARGB32();
                                _pendingBatch.add({
                                  'points': normPts,
                                  'color': col,
                                  'width': _isEraser ? _brushWidth * 2.2 : _brushWidth,
                                });
                              }
                              setState(() => _activePoints = []);
                            }
                          : null,
                      child: CustomPaint(
                        painter: _SketchPainter(
                          strokes: strokes,
                          activePoints: _activePoints,
                          activeColor: _isEraser ? Colors.white : _selectedColor,
                          activeWidth: _isEraser ? _brushWidth * 2.2 : _brushWidth,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          if (isDrawer) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ..._palette.map((c) => GestureDetector(
                        onTap: () => setState(() {
                          _selectedColor = c;
                          _isEraser = false;
                        }),
                        child: Container(
                          width: 24,
                          height: 24,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: (!_isEraser && _selectedColor == c) ? AppColors.primary : Colors.grey.shade300,
                              width: (!_isEraser && _selectedColor == c) ? 2.5 : 1,
                            ),
                          ),
                        ),
                      )),
                  IconButton(
                    icon: Icon(Icons.auto_fix_normal_rounded, color: _isEraser ? AppColors.primary : context.ssTextSecondary),
                    tooltip: 'Eraser',
                    onPressed: () => setState(() => _isEraser = !_isEraser),
                  ),
                  for (final w in const [3.0, 6.0, 11.0])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: ChoiceChip(
                        label: Text('${w.toInt()}'),
                        selected: _brushWidth == w,
                        onSelected: (_) => setState(() => _brushWidth = w),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.undo_rounded),
                    tooltip: 'Undo',
                    onPressed: () => widget.onMove({'op': 'undo'}),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_sweep_rounded),
                    tooltip: 'Clear',
                    onPressed: () => widget.onMove({'op': 'clear'}),
                  ),
                ],
              ),
            ),
          ] else ...[
            if (guesses.isNotEmpty)
              SizedBox(
                height: 28,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: guesses
                      .map((g) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Chip(label: Text(g['text'].toString(), style: AppTypography.caption)),
                          ))
                      .toList(),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _guessCtrl,
                    decoration: const InputDecoration(labelText: 'Type your guess', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final g = _guessCtrl.text.trim();
                    if (g.isNotEmpty) {
                      _guessCtrl.clear();
                      widget.onMove({'op': 'guess', 'guess': g});
                    }
                  },
                  child: const Text('Guess'),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

class _SketchPainter extends CustomPainter {
  _SketchPainter({
    required this.strokes,
    required this.activePoints,
    required this.activeColor,
    required this.activeWidth,
  });

  final List<Map<String, dynamic>> strokes;
  final List<Offset> activePoints;
  final Color activeColor;
  final double activeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final pts = (s['points'] as List? ?? []);
      if (pts.isEmpty) continue;
      final paint = Paint()
        ..color = Color((s['color'] as int?) ?? 0xFF1F1B24)
        ..strokeWidth = ((s['width'] as num?) ?? 4.0).toDouble()
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      if (pts.length == 1) {
        final p = pts.first as Map;
        canvas.drawCircle(
          Offset(((p['x'] as num).toDouble()) * size.width, ((p['y'] as num).toDouble()) * size.height),
          paint.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
        continue;
      }
      final path = Path();
      for (var i = 0; i < pts.length; i++) {
        final p = pts[i] as Map;
        final off = Offset(((p['x'] as num).toDouble()) * size.width, ((p['y'] as num).toDouble()) * size.height);
        if (i == 0) {
          path.moveTo(off.dx, off.dy);
        } else {
          path.lineTo(off.dx, off.dy);
        }
      }
      canvas.drawPath(path, paint);
    }

    if (activePoints.isNotEmpty) {
      final paint = Paint()
        ..color = activeColor
        ..strokeWidth = activeWidth
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      final path = Path()..moveTo(activePoints.first.dx, activePoints.first.dy);
      for (var i = 1; i < activePoints.length; i++) {
        path.lineTo(activePoints[i].dx, activePoints[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SketchPainter oldDelegate) => true;
}

/// Interactive Two-Player Ludo board with animated dice, 52-cell track, safe cells, home stretch & 4 tokens/player.
class LudoBoardWidget extends StatefulWidget {
  const LudoBoardWidget({
    super.key,
    required this.state,
    required this.session,
    required this.uid,
    required this.onMove,
  });

  final Map<String, dynamic> state;
  final Map<String, dynamic> session;
  final String uid;
  final ArcadeMoveCallback onMove;

  @override
  State<LudoBoardWidget> createState() => _LudoBoardWidgetState();
}

class _LudoBoardWidgetState extends State<LudoBoardWidget> with SingleTickerProviderStateMixin {
  late final AnimationController _diceAnim;

  @override
  void initState() {
    super.initState();
    _diceAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  }

  @override
  void dispose() {
    _diceAnim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p1 = widget.session['player1_id'].toString();
    final p2 = widget.session['player2_id'].toString();
    final other = widget.uid == p1 ? p2 : p1;
    final stepsMap = (widget.state['steps'] as Map? ?? {});
    final tokensMap = (widget.state['tokens'] as Map? ?? {});
    final mySteps = (stepsMap[widget.uid] as List? ?? [-1, -1, -1, -1]).cast<int>();
    final otherSteps = (stepsMap[other] as List? ?? [-1, -1, -1, -1]).cast<int>();
    final myTokens = (tokensMap[widget.uid] as List? ?? [-1, -1, -1, -1]).cast<int>();
    final otherTokens = (tokensMap[other] as List? ?? [-1, -1, -1, -1]).cast<int>();
    final dice = widget.state['dice'];
    final isMyTurn = widget.state['turn'] == widget.uid;
    final awaiting = widget.state['awaiting_move'] == true;
    final lastEvent = (widget.state['last_event'] ?? '').toString();

    return Column(
      children: [
        if (lastEvent.isNotEmpty)
          Text(lastEvent, style: AppTypography.bodySmall.copyWith(color: context.ssPrimary, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Expanded(
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                color: context.ssSurface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: context.ssBorder),
              ),
              child: CustomPaint(
                painter: _LudoBoardPainter(
                  p1Tokens: (tokensMap[p1] as List? ?? [-1, -1, -1, -1]).cast<int>(),
                  p2Tokens: (tokensMap[p2] as List? ?? [-1, -1, -1, -1]).cast<int>(),
                  p1Steps: (stepsMap[p1] as List? ?? [-1, -1, -1, -1]).cast<int>(),
                  p2Steps: (stepsMap[p2] as List? ?? [-1, -1, -1, -1]).cast<int>(),
                  isUserP1: widget.uid == p1,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            RotationTransition(
              turns: Tween(begin: 0.0, end: 1.0).animate(_diceAnim),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    '${dice ?? '?'}',
                    style: AppTypography.headlineSmall.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: (isMyTurn && !awaiting)
                  ? () {
                      _diceAnim.forward(from: 0);
                      widget.onMove({'op': 'roll'});
                    }
                  : null,
              icon: const Icon(Icons.casino_rounded),
              label: const Text('Roll Dice'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: List.generate(4, (i) {
            final s = mySteps[i];
            final canMove = isMyTurn &&
                awaiting &&
                dice is int &&
                ((s == -1 && dice == 6) || (s >= 0 && s < 57 && s + dice <= 57));
            return ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: canMove ? AppColors.primary : context.ssSurfaceHigh,
                foregroundColor: canMove ? Colors.white : context.ssTextSecondary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              onPressed: canMove ? () => widget.onMove({'op': 'move_token', 'token_index': i}) : null,
              child: Text(
                'T${i + 1}: ${s == -1 ? 'Base' : s == 57 ? 'Home' : 'S$s'}${myTokens[i] >= 0 && myTokens[i] < 52 ? ' (#${myTokens[i]})' : ''}',
                style: AppTypography.caption.copyWith(fontWeight: FontWeight.w700),
              ),
            );
          }),
        ),
        const SizedBox(height: 4),
        Text(
          'Partner Home: ${otherSteps.where((s) => s == 57).length}/4 • Active: ${otherTokens.where((t) => t >= 0 && t < 52).length}',
          style: AppTypography.caption.copyWith(color: context.ssTextSecondary),
        ),
      ],
    );
  }
}

class _LudoBoardPainter extends CustomPainter {
  _LudoBoardPainter({
    required this.p1Tokens,
    required this.p2Tokens,
    required this.p1Steps,
    required this.p2Steps,
    required this.isUserP1,
  });

  final List<int> p1Tokens;
  final List<int> p2Tokens;
  final List<int> p1Steps;
  final List<int> p2Steps;
  final bool isUserP1;

  static const Set<int> _safeCells = {0, 8, 13, 21, 26, 34, 39, 47};

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;
    final r = math.min(w, h) * 0.39;

    // Outer 52-cell track ring
    final ringPaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(Offset(cx, cy), r, ringPaint);

    // Home center circle
    canvas.drawCircle(
      Offset(cx, cy),
      r * 0.26,
      Paint()..color = AppColors.primary.withValues(alpha: 0.18),
    );

    // Draw 52 track cells
    for (var i = 0; i < 52; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / 52);
      final pos = Offset(cx + r * math.cos(angle), cy + r * math.sin(angle));
      final isSafe = _safeCells.contains(i);
      canvas.drawCircle(
        pos,
        isSafe ? 5.2 : 3.2,
        Paint()..color = isSafe ? Colors.amber : Colors.grey.withValues(alpha: 0.45),
      );
    }

    // Draw tokens on track / base / home
    _drawPlayerTokens(canvas, size, cx, cy, r, p1Tokens, p1Steps, isUserP1 ? AppColors.primary : AppColors.secondaryDark, true);
    _drawPlayerTokens(canvas, size, cx, cy, r, p2Tokens, p2Steps, isUserP1 ? AppColors.secondaryDark : AppColors.primary, false);
  }

  void _drawPlayerTokens(
    Canvas canvas,
    Size size,
    double cx,
    double cy,
    double r,
    List<int> tokens,
    List<int> steps,
    Color color,
    bool isTopLeftBase,
  ) {
    for (var i = 0; i < 4; i++) {
      final step = steps[i];
      final tok = tokens[i];
      Offset pos;
      if (step == -1) {
        final bx = isTopLeftBase ? 26.0 + (i % 2) * 18 : size.width - 44.0 + (i % 2) * 18;
        final by = isTopLeftBase ? 26.0 + (i ~/ 2) * 18 : size.height - 44.0 + (i ~/ 2) * 18;
        pos = Offset(bx, by);
      } else if (step == 57) {
        pos = Offset(cx + (i - 1.5) * 8, cy + (isTopLeftBase ? -8 : 8));
      } else if (step >= 52) {
        final frac = (step - 51) / 6.0;
        final baseAngle = isTopLeftBase ? -math.pi / 2 : math.pi / 2;
        final dist = r * (1.0 - frac * 0.72);
        pos = Offset(cx + dist * math.cos(baseAngle), cy + dist * math.sin(baseAngle));
      } else {
        final angle = -math.pi / 2 + (2 * math.pi * (tok % 52) / 52);
        pos = Offset(cx + r * math.cos(angle), cy + r * math.sin(angle));
      }
      canvas.drawCircle(pos, 7.5, Paint()..color = color);
      canvas.drawCircle(
        pos,
        7.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LudoBoardPainter oldDelegate) => true;
}

/// Interactive 3x3 Dots & Boxes board with clickable horizontal & vertical edges.
class DotsAndBoxesWidget extends StatelessWidget {
  const DotsAndBoxesWidget({
    super.key,
    required this.state,
    required this.uid,
    required this.onMove,
  });

  final Map<String, dynamic> state;
  final String uid;
  final ArcadeMoveCallback onMove;

  @override
  Widget build(BuildContext context) {
    final hEdges = (state['h_edges'] as List? ?? List.filled(12, false)).cast<bool>();
    final vEdges = (state['v_edges'] as List? ?? List.filled(12, false)).cast<bool>();
    final boxes = (state['boxes'] as List? ?? List.filled(9, '')).cast<String>();
    final scores = (state['scores'] as Map? ?? {});

    return Column(
      children: [
        Text('Scores: ${scores.values.join(' - ')}', style: AppTypography.titleLarge.copyWith(color: context.ssPrimary)),
        const SizedBox(height: 12),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(7, (rowIdx) {
                  if (rowIdx.isEven) {
                    final r = rowIdx ~/ 2;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var c = 0; c < 3; c++) ...[
                          _dot(context),
                          Expanded(
                            child: GestureDetector(
                              onTap: hEdges[r * 3 + c] ? null : () => onMove({'orientation': 'h', 'index': r * 3 + c}),
                              child: Container(
                                height: 14,
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(
                                  color: hEdges[r * 3 + c] ? AppColors.primary : context.ssSurfaceHigh,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          ),
                        ],
                        _dot(context),
                      ],
                    );
                  }
                  final r = rowIdx ~/ 2;
                  return Expanded(
                    child: Row(
                      children: [
                        for (var c = 0; c < 3; c++) ...[
                          GestureDetector(
                            onTap: vEdges[r * 4 + c] ? null : () => onMove({'orientation': 'v', 'index': r * 4 + c}),
                            child: Container(
                              width: 14,
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                color: vEdges[r * 4 + c] ? AppColors.primary : context.ssSurfaceHigh,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: boxes[r * 3 + c].isEmpty
                                    ? Colors.transparent
                                    : (boxes[r * 3 + c] == uid
                                        ? AppColors.primary.withValues(alpha: 0.25)
                                        : AppColors.secondaryDark.withValues(alpha: 0.25)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: boxes[r * 3 + c].isEmpty
                                  ? null
                                  : Center(
                                      child: Text(
                                        boxes[r * 3 + c] == uid ? 'YOU' : 'PTN',
                                        style: AppTypography.caption.copyWith(fontWeight: FontWeight.w800),
                                      ),
                                    ),
                            ),
                          ),
                        ],
                        GestureDetector(
                          onTap: vEdges[r * 4 + 3] ? null : () => onMove({'orientation': 'v', 'index': r * 4 + 3}),
                          child: Container(
                            width: 14,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(
                              color: vEdges[r * 4 + 3] ? AppColors.primary : context.ssSurfaceHigh,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dot(BuildContext context) => Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: context.ssTextPrimary, shape: BoxShape.circle),
      );
}
