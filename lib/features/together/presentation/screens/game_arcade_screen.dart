import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../../../core/services/app_config_service.dart';
import '../../../../shared/widgets/romantic_glass_card.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../widgets/arcade_boards.dart';

class GameArcadeScreen extends ConsumerStatefulWidget {
  const GameArcadeScreen({super.key});

  @override
  ConsumerState<GameArcadeScreen> createState() => _GameArcadeScreenState();
}

class _GameArcadeScreenState extends ConsumerState<GameArcadeScreen> {
  bool _loading = true;
  bool _isRefreshing = false;
  String? _busyGameId;
  String? _busySessionId;
  Timer? _roomPollTimer;
  List<Map<String, dynamic>> _sessions = [];
  Map<String, dynamic> _stats = {};

  static const List<_ArcadeGameMeta> _catalog = [
    _ArcadeGameMeta(
      'tic_tac_toe',
      'Tic-Tac-Toe',
      'Quick Games',
      Icons.grid_3x3_rounded,
      '3x3 online duel with winning line detection',
      Color(0xFFE91E63),
      'Take turns placing X and O on the 3x3 grid. First to align 3 wins!',
    ),
    _ArcadeGameMeta(
      'rock_paper_scissors',
      'Rock Paper Scissors',
      'Quick Games',
      Icons.front_hand_rounded,
      'Single, Best-of-3, or Best-of-5 sealed reveal',
      Color(0xFF9C27B0),
      'Pick Rock, Paper, or Scissors secretly. Choices reveal simultaneously!',
    ),
    _ArcadeGameMeta(
      'connect_four',
      'Connect Four',
      'Strategy Games',
      Icons.view_comfy_rounded,
      '7x6 gravity token drop & 4-in-a-row',
      Color(0xFF3F51B5),
      'Drop tokens into columns. Connect 4 horizontally, vertically, or diagonally.',
    ),
    _ArcadeGameMeta(
      'memory_match',
      'Memory Match',
      'Quick Games',
      Icons.style_rounded,
      'Shared randomized card pairs',
      Color(0xFF00897B),
      'Flip two cards per turn. Match pairs to score points!',
    ),
    _ArcadeGameMeta(
      'dots_and_boxes',
      'Dots & Boxes',
      'Strategy Games',
      Icons.border_all_rounded,
      'Claim boxes & earn bonus turns',
      Color(0xFFF57C00),
      'Tap edges between dots. Completing a box scores 1 point and grants a bonus turn.',
    ),
    _ArcadeGameMeta(
      'draw_and_guess',
      'Draw & Guess',
      'Creative Games',
      Icons.brush_rounded,
      'Shared sketch canvas, timer & word guessing',
      Color(0xFFD81B60),
      'Set a secret word and draw within 90s while your partner guesses!',
    ),
    _ArcadeGameMeta(
      'jigsaw_puzzle',
      'Couple Jigsaw',
      'Cooperative Games',
      Icons.extension_rounded,
      'Cooperative drag-and-drop puzzle (3x3–5x5)',
      Color(0xFF2E7D32),
      'Work together to drag and drop every puzzle piece into its matching slot.',
    ),
    _ArcadeGameMeta(
      'ludo',
      'Two-Player Ludo',
      'Strategy Games',
      Icons.casino_rounded,
      '4 tokens, safe cells, captures & server dice',
      Color(0xFF6A1B9A),
      'Roll a 6 to enter from base. Land on partner tokens (except star safe cells) to capture. Get all 4 tokens Home!',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadArcade();
    _roomPollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted) _loadArcade(silent: true);
    });
  }

  @override
  void dispose() {
    _roomPollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadArcade({bool silent = false}) async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    if (!silent) {
      await AppConfigService.instance.sync();
    }
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) {
      _isRefreshing = false;
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (!silent && _sessions.isEmpty) setState(() => _loading = true);
    try {
      final res = await http
          .get(
            Uri.parse(
              '${AuthNotifier.apiBaseUrl}/api/arcade/sessions?couple_id=${Uri.encodeComponent(user.coupleId!)}',
            ),
            headers: AuthNotifier.authHeaders(),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && mounted) {
        final d = jsonDecode(res.body) as Map<String, dynamic>;
        setState(() {
          _sessions = (d['sessions'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
          _stats = (d['stats'] as Map<String, dynamic>?) ?? {};
        });
      }
    } catch (_) {
    } finally {
      _isRefreshing = false;
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _invitePartner(_ArcadeGameMeta game) async {
    if (_busyGameId != null) return;
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;
    Map<String, dynamic> options = {};
    if (game.id == 'rock_paper_scissors') {
      final picked = await showModalBottomSheet<int>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(title: Text('Select Match Format', style: TextStyle(fontWeight: FontWeight.w700))),
              ListTile(title: const Text('Single Round (1)'), onTap: () => Navigator.pop(ctx, 1)),
              ListTile(title: const Text('Best of 3'), onTap: () => Navigator.pop(ctx, 3)),
              ListTile(title: const Text('Best of 5'), onTap: () => Navigator.pop(ctx, 5)),
            ],
          ),
        ),
      );
      if (picked == null) return;
      options['best_of'] = picked;
    } else if (game.id == 'jigsaw_puzzle') {
      final picked = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(title: Text('Select Puzzle Difficulty', style: TextStyle(fontWeight: FontWeight.w700))),
              ListTile(title: const Text('Easy (3x3 — 9 pieces)'), onTap: () => Navigator.pop(ctx, 'easy')),
              ListTile(title: const Text('Medium (4x4 — 16 pieces)'), onTap: () => Navigator.pop(ctx, 'medium')),
              ListTile(title: const Text('Hard (5x5 — 25 pieces)'), onTap: () => Navigator.pop(ctx, 'hard')),
            ],
          ),
        ),
      );
      if (picked == null) return;
      options['difficulty'] = picked;
    } else if (game.id == 'memory_match') {
      final picked = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(title: Text('Select Grid Size', style: TextStyle(fontWeight: FontWeight.w700))),
              ListTile(title: const Text('Easy (6 Pairs)'), onTap: () => Navigator.pop(ctx, 'easy')),
              ListTile(title: const Text('Medium (8 Pairs)'), onTap: () => Navigator.pop(ctx, 'medium')),
            ],
          ),
        ),
      );
      if (picked == null) return;
      options['difficulty'] = picked;
    }

    setState(() => _busyGameId = game.id);
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/arcade/invite'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'couple_id': user.coupleId, 'game_type': game.id, 'options': options}),
      );
      if ((res.statusCode == 200 || res.statusCode == 201) && mounted) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final sess = decoded['session'] as Map<String, dynamic>;
        if (decoded['deduplicated'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Joining your active ${game.title} room.')),
          );
        }
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ArcadeSessionScreen(initialSession: sess)),
        );
        _loadArcade(silent: true);
      } else if (mounted) {
        final body = ApiErrorHandler.decodeJsonMap(res);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiErrorHandler.friendlyMessage(body['error'] ?? 'Could not create game room.'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiErrorHandler.friendlyMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyGameId = null);
    }
  }

  Future<void> _respondInvite(String sid, String action) async {
    if (_busySessionId != null) return;
    setState(() => _busySessionId = sid);
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/arcade/respond'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'session_id': sid, 'action': action}),
      );
      if (res.statusCode == 200 && action == 'accept' && mounted) {
        final sess = jsonDecode(res.body)['session'] as Map<String, dynamic>;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ArcadeSessionScreen(initialSession: sess)),
        );
      } else if (res.statusCode >= 400 && mounted) {
        final body = ApiErrorHandler.decodeJsonMap(res);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiErrorHandler.friendlyMessage(body['error'] ?? 'Could not respond to invitation.'))),
        );
      }
      _loadArcade(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiErrorHandler.friendlyMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busySessionId = null);
    }
  }

  String _formatGameName(String raw) {
    final found = _catalog.where((g) => g.id == raw);
    if (found.isNotEmpty) return found.first.title;
    return raw.replaceAll('_', ' ').split(' ').map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
  }

  String _formatDuration(dynamic secs) {
    if (secs is! num || secs <= 0) return '';
    final total = secs.toInt();
    final m = total ~/ 60;
    final s = total % 60;
    return m > 0 ? '${m}m ${s}s' : '${s}s';
  }

  String _formatDateTime(dynamic raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return '';
    return DateFormat('MMM d • h:mm a').format(dt);
  }

  void _showInstructions(_ArcadeGameMeta g) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(g.icon, color: g.accent),
            const SizedBox(width: 8),
            Expanded(child: Text(g.title)),
          ],
        ),
        content: Text(g.instructions),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isConnected = user != null && user.isConnectedToPartner;
    final achievements = (_stats['achievements'] as List? ?? []).cast<String>();
    final arcadeEnabled = AppConfigService.instance.isFeatureEnabled('game_arcade');
    final visibleCatalog = _catalog.where((g) => AppConfigService.instance.isGameEnabled(g.id)).toList();

    final activeSessions = _sessions
        .where((s) => s['status'] == 'invited' || s['status'] == 'active')
        .toList();
    final historySessions = _sessions
        .where((s) => s['status'] == 'completed' || s['status'] == 'forfeited')
        .toList();
    final playerStats = (_stats['player_stats'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: context.ssBg,
        appBar: AppBar(
          title: const Text('SoulSync Game Arcade'),
          actions: [
            IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadArcade),
          ],
          bottom: (!arcadeEnabled || !isConnected)
              ? null
              : TabBar(
                  labelColor: context.ssPrimary,
                  unselectedLabelColor: context.ssTextSecondary,
                  indicatorColor: context.ssPrimary,
                  tabs: [
                    Tab(
                      text: activeSessions.isEmpty
                          ? 'Play'
                          : 'Play (${activeSessions.length} Live)',
                    ),
                    Tab(text: 'History (${historySessions.length})'),
                  ],
                ),
        ),
        body: !arcadeEnabled
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    AppConfigService.instance.unavailableMessage('game_arcade'),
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
                        'Connect with your partner to play live multiplayer games together.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary),
                      ),
                    ),
                  )
                : _loading
                    ? Center(child: CircularProgressIndicator(color: context.ssPrimary))
                    : TabBarView(
                        children: [
                          // TAB 1: Clean Play screen (Active Game highlight + Available Games grid)
                          RefreshIndicator(
                            onRefresh: _loadArcade,
                            child: ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                if (activeSessions.isNotEmpty) ...[
                                  Row(
                                    children: [
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                          color: AppColors.success,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text('Active Game Rooms', style: AppTypography.headlineSmall),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ...activeSessions.map((s) {
                                    final sid = s['id'].toString();
                                    final isBusy = _busySessionId == sid;
                                    final isActive = s['status'] == 'active';
                                    final isInvitee = s['status'] == 'invited' && s['player1_id'] != user.id;
                                    final hostName = (s['player1_name'] ?? 'Partner').toString();
                                    final gameTitle = _formatGameName(s['game_type'].toString());
                                    final shortRoomId = sid.length > 6 ? sid.substring(sid.length - 4) : sid;
                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: isActive ? context.ssSuccessBg : context.ssInfoBg,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: isActive ? context.ssSuccessBorder : context.ssInfoBorder,
                                          width: 1.4,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: isActive ? AppColors.success : AppColors.info,
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  isActive ? 'PLAYING NOW' : 'INVITED',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  gameTitle,
                                                  style: AppTypography.titleMedium.copyWith(
                                                    color: isActive ? context.ssSuccessText : context.ssInfoText,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Text(
                                                '#$shortRoomId',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: isActive ? context.ssSuccessText : context.ssInfoText,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            isActive
                                                ? 'Currently playing: ${s['player1_name'] ?? 'Partner 1'} & ${s['player2_name'] ?? 'Partner 2'}'
                                                : '$hostName invited you to play',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: isActive ? context.ssSuccessText : context.ssInfoText,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.end,
                                            children: isInvitee
                                                ? [
                                                    TextButton(
                                                      onPressed: isBusy ? null : () => _respondInvite(sid, 'decline'),
                                                      child: const Text('Decline'),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    ElevatedButton(
                                                      onPressed: isBusy ? null : () => _respondInvite(sid, 'accept'),
                                                      child: isBusy
                                                          ? const SizedBox(
                                                              width: 16,
                                                              height: 16,
                                                              child: CircularProgressIndicator(strokeWidth: 2),
                                                            )
                                                          : const Text('Join Game'),
                                                    ),
                                                  ]
                                                : [
                                                    ElevatedButton.icon(
                                                      onPressed: isBusy
                                                          ? null
                                                          : () async {
                                                              await Navigator.push(
                                                                context,
                                                                MaterialPageRoute(
                                                                  builder: (_) => ArcadeSessionScreen(initialSession: s),
                                                                ),
                                                              );
                                                              _loadArcade(silent: true);
                                                            },
                                                      icon: const Icon(Icons.sports_esports_rounded, size: 16),
                                                      label: Text(isActive ? 'Join Room' : 'Open Room'),
                                                    ),
                                                  ],
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                                  const SizedBox(height: 14),
                                ],
                                Text('Play Together', style: AppTypography.headlineSmall),
                                const SizedBox(height: 10),
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 10,
                                    crossAxisSpacing: 10,
                                    childAspectRatio: 0.90,
                                  ),
                                  itemCount: visibleCatalog.length,
                                  itemBuilder: (_, i) {
                                    final g = visibleCatalog[i];
                                    final isBusy = _busyGameId == g.id;
                                    final hasActive = activeSessions.any((s) => s['game_type'] == g.id);
                                    return RomanticGlassCard(
                                      padding: const EdgeInsets.all(14),
                                      borderRadius: 20,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(8),
                                                decoration: BoxDecoration(
                                                  color: g.accent.withValues(alpha: 0.16),
                                                  borderRadius: BorderRadius.circular(12),
                                                ),
                                                child: Icon(g.icon, color: g.accent, size: 24),
                                              ),
                                              IconButton(
                                                icon: Icon(Icons.info_outline_rounded, size: 20, color: context.ssTextSecondary),
                                                onPressed: () => _showInstructions(g),
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(g.title, style: AppTypography.titleMedium.copyWith(color: context.ssTextPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                          Text(g.category, style: AppTypography.caption.copyWith(color: g.accent, fontWeight: FontWeight.w700)),
                                          const SizedBox(height: 4),
                                          Expanded(
                                            child: Text(
                                              g.desc,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.caption.copyWith(color: context.ssTextSecondary),
                                            ),
                                          ),
                                          SizedBox(
                                            width: double.infinity,
                                            child: ElevatedButton(
                                              style: ElevatedButton.styleFrom(backgroundColor: g.accent, foregroundColor: Colors.white),
                                              onPressed: (_busyGameId != null) ? null : () => _invitePartner(g),
                                              child: isBusy
                                                  ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child: CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                                      ),
                                                    )
                                                  : Text(hasActive ? 'Join Room' : 'Invite'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),

                          // TAB 2: Dedicated Game History & Statistics
                          RefreshIndicator(
                            onRefresh: _loadArcade,
                            child: ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                RomanticGlassCard(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Couple Scoreboard', style: AppTypography.titleLarge),
                                      const SizedBox(height: 12),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                                        children: [
                                          _ArcadeStat('Played', '${_stats['total_games_played'] ?? 0}'),
                                          _ArcadeStat('Wins', '${_stats['wins'] ?? 0}'),
                                          _ArcadeStat('Losses', '${_stats['losses'] ?? 0}'),
                                          _ArcadeStat('Draws', '${_stats['draws'] ?? 0}'),
                                          _ArcadeStat('Co-op', '${_stats['cooperative_completed'] ?? 0}'),
                                        ],
                                      ),
                                      if (playerStats.isNotEmpty) ...[
                                        const Divider(height: 24),
                                        ...playerStats.map((ps) => Padding(
                                              padding: const EdgeInsets.only(bottom: 8),
                                              child: Row(
                                                children: [
                                                  CircleAvatar(
                                                    radius: 14,
                                                    backgroundColor: context.ssPrimary.withValues(alpha: 0.16),
                                                    child: Text(
                                                      ((ps['name'] ?? 'P').toString().isNotEmpty ? (ps['name'] ?? 'P').toString()[0] : 'P').toUpperCase(),
                                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.ssPrimary),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      (ps['name'] ?? 'Player').toString(),
                                                      style: AppTypography.titleMedium.copyWith(fontSize: 13.5),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  Text(
                                                    '${ps['played'] ?? 0}P • ${ps['wins'] ?? 0}W • ${ps['losses'] ?? 0}L • ${ps['draws'] ?? 0}D',
                                                    style: AppTypography.caption.copyWith(
                                                      color: context.ssTextSecondary,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            )),
                                      ],
                                      if (achievements.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: achievements
                                              .map((a) => Chip(
                                                    avatar: const Icon(Icons.emoji_events_rounded, size: 16, color: Colors.amber),
                                                    label: Text(a, style: AppTypography.caption),
                                                  ))
                                              .toList(),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text('Completed Games', style: AppTypography.headlineSmall),
                                const SizedBox(height: 8),
                                if (historySessions.isEmpty)
                                  RomanticGlassCard(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      'No completed games yet. Start a match from the Play tab to build your couple history!',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary),
                                    ),
                                  )
                                else
                                  ...historySessions.map((s) {
                                    final isCoop = s['is_cooperative_win'] == true;
                                    final isDraw = s['is_draw'] == true;
                                    final winnerId = s['winner_id'];
                                    final didWin = winnerId == user.id;
                                    final badgeText = isCoop
                                        ? 'Co-op Win'
                                        : isDraw
                                            ? 'Draw'
                                            : didWin
                                                ? 'You Won'
                                                : 'Partner Won';
                                    final badgeBg = isCoop || didWin
                                        ? context.ssSuccessBg
                                        : isDraw
                                            ? context.ssInfoBg
                                            : context.ssWarningBg;
                                    final badgeFg = isCoop || didWin
                                        ? context.ssSuccessText
                                        : isDraw
                                            ? context.ssInfoText
                                            : context.ssWarningText;
                                    final dur = _formatDuration(s['duration_seconds']);
                                    final when = _formatDateTime(s['completed_at'] ?? s['updated_at']);
                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      color: context.ssSurface,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        side: BorderSide(color: context.ssBorder),
                                      ),
                                      child: ListTile(
                                        title: Text(
                                          _formatGameName(s['game_type'].toString()),
                                          style: AppTypography.titleMedium.copyWith(color: context.ssTextPrimary),
                                        ),
                                        subtitle: Text(
                                          [when, if (dur.isNotEmpty) dur].where((x) => x.isNotEmpty).join(' • '),
                                          style: AppTypography.caption.copyWith(color: context.ssTextSecondary),
                                        ),
                                        trailing: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: badgeBg,
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            badgeText,
                                            style: TextStyle(color: badgeFg, fontSize: 11, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                              ],
                            ),
                          ),
                        ],
                      ),
      ),
    );
  }
}

class _ArcadeGameMeta {
  const _ArcadeGameMeta(this.id, this.title, this.category, this.icon, this.desc, this.accent, this.instructions);
  final String id;
  final String title;
  final String category;
  final IconData icon;
  final String desc;
  final Color accent;
  final String instructions;
}

class _ArcadeStat extends StatelessWidget {
  const _ArcadeStat(this.label, this.val);
  final String label;
  final String val;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(val, style: AppTypography.headlineSmall.copyWith(color: context.ssPrimary)),
        Text(label, style: AppTypography.caption.copyWith(color: context.ssTextSecondary)),
      ],
    );
  }
}

class ArcadeSessionScreen extends ConsumerStatefulWidget {
  const ArcadeSessionScreen({super.key, required this.initialSession});
  final Map<String, dynamic> initialSession;

  @override
  ConsumerState<ArcadeSessionScreen> createState() => _ArcadeSessionScreenState();
}

class _ArcadeSessionScreenState extends ConsumerState<ArcadeSessionScreen> {
  late Map<String, dynamic> _sess;
  Timer? _pollTimer;
  final Uuid _uuid = const Uuid();
  bool _soundEnabled = true;
  bool _hapticsEnabled = true;

  @override
  void initState() {
    super.initState();
    _sess = Map<String, dynamic>.from(widget.initialSession);
    _pollTimer = Timer.periodic(const Duration(milliseconds: 2200), (_) => _refresh());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _feedback({bool heavy = false}) {
    if (_hapticsEnabled) {
      if (heavy) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }
    if (_soundEnabled) {
      SystemSound.play(SystemSoundType.click);
    }
  }

  Future<void> _refresh() async {
    try {
      final res = await http.get(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/arcade/sessions/${_sess['id']}'),
        headers: AuthNotifier.authHeaders(),
      );
      if (res.statusCode == 200 && mounted) {
        setState(() => _sess = jsonDecode(res.body)['session'] as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  Future<void> _sendMove(Map<String, dynamic> move, {int? expectedVersion}) async {
    _feedback();
    try {
      final payload = <String, dynamic>{
        'session_id': _sess['id'],
        'action_id': _uuid.v4(),
        'move': move,
      };
      if (expectedVersion != null) {
        payload['expected_version'] = expectedVersion;
      }
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/arcade/move'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode(payload),
      );
      if (res.statusCode == 200 && mounted) {
        final next = jsonDecode(res.body)['session'] as Map<String, dynamic>;
        if (next['status'] == 'completed') _feedback(heavy: true);
        setState(() => _sess = next);
      } else if (mounted) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        if (decoded['session'] is Map<String, dynamic>) {
          setState(() => _sess = decoded['session'] as Map<String, dynamic>);
        }
        final err = decoded['error'] ?? 'Invalid move';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err.toString())));
      }
    } catch (_) {}
  }

  Future<void> _leaveOrForfeit() async {
    final isActive = _sess['status'] == 'active';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isActive ? 'Forfeit Match?' : 'Leave Invitation?'),
        content: Text(isActive
            ? 'Leaving an active match will forfeit the win to your partner.'
            : 'Cancel this pending game invitation?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(isActive ? 'Forfeit' : 'Leave')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/arcade/leave'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'session_id': _sess['id']}),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {}
  }

  Future<void> _rematch() async {
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/arcade/rematch'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'session_id': _sess['id']}),
      );
      if (res.statusCode == 201 && mounted) {
        setState(() => _sess = jsonDecode(res.body)['session'] as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final uid = user?.id ?? '';
    final gtype = _sess['game_type'].toString();
    final status = _sess['status'].toString();
    final st = (_sess['state'] as Map<String, dynamic>?) ?? {};
    final isMyTurn = st['turn'] == uid || st['turn'] == 'both';

    String statusLabel;
    if (status == 'invited') {
      statusLabel = 'Waiting for partner to accept...';
    } else if (status == 'expired') {
      statusLabel = 'Invitation Expired';
    } else if (status == 'timed_out') {
      statusLabel = 'Session Timed Out';
    } else if (status == 'forfeited') {
      statusLabel = _sess['winner_id'] == uid ? 'Partner Forfeited — You Won!' : 'You Forfeited';
    } else if (status == 'declined') {
      statusLabel = 'Invitation Declined';
    } else if (status == 'completed') {
      statusLabel = _sess['is_draw'] == true
          ? 'Draw!'
          : _sess['is_cooperative_win'] == true
              ? 'Completed Together!'
              : (_sess['winner_id'] == uid ? 'You Won!' : 'Partner Won!');
    } else {
      statusLabel = isMyTurn ? 'Your Turn' : 'Partner\'s Turn';
    }

    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(
        title: Text(gtype.replaceAll('_', ' ').toUpperCase(), overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: Icon(_soundEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded),
            tooltip: 'Toggle Sound',
            onPressed: () => setState(() => _soundEnabled = !_soundEnabled),
          ),
          IconButton(
            icon: Icon(_hapticsEnabled ? Icons.vibration_rounded : Icons.smartphone_rounded),
            tooltip: 'Toggle Vibration',
            onPressed: () => setState(() => _hapticsEnabled = !_hapticsEnabled),
          ),
          if (status == 'completed' || status == 'forfeited' || status == 'timed_out')
            TextButton(onPressed: _rematch, child: const Text('Rematch'))
          else if (status == 'active' || status == 'invited')
            IconButton(
              icon: const Icon(Icons.exit_to_app_rounded),
              tooltip: 'Leave / Forfeit',
              onPressed: _leaveOrForfeit,
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            RomanticGlassCard(
              padding: const EdgeInsets.all(12),
              borderRadius: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      statusLabel,
                      style: AppTypography.titleMedium.copyWith(color: context.ssPrimary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text('v${_sess['version'] ?? 1}', style: AppTypography.caption),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(child: _buildBoard(gtype, st, uid)),
          ],
        ),
      ),
    );
  }

  Widget _buildBoard(String gtype, Map<String, dynamic> st, String uid) {
    if (gtype == 'tic_tac_toe') {
      final board = (st['board'] as List? ?? List.filled(9, '')).cast<String>();
      final winLine = (st['winning_line'] as List? ?? []).cast<int>();
      return Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8),
            itemCount: 9,
            itemBuilder: (_, i) {
              final isWin = winLine.contains(i);
              return InkWell(
                onTap: () => _sendMove({'cell': i}),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    color: isWin ? context.ssPrimary.withValues(alpha: 0.25) : context.ssSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: isWin ? context.ssPrimary : context.ssBorder),
                  ),
                  child: Center(
                    child: Text(
                      board[i],
                      style: AppTypography.displayLarge.copyWith(color: context.ssTextPrimary),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    }

    if (gtype == 'rock_paper_scissors') {
      final scores = (st['scores'] as Map? ?? {});
      final myChoice = (st['choices'] as Map? ?? {})[uid];
      final reveal = st['last_reveal'] as Map?;
      final history = (st['round_history'] as List? ?? []).cast<Map<String, dynamic>>();
      final bestOf = (st['best_of'] as int?) ?? 3;
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            bestOf == 1 ? 'Single Round Match' : 'Round ${st['round'] ?? 1} (Best of $bestOf)',
            style: AppTypography.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text('Scores: ${scores.values.join(' - ')}', style: AppTypography.titleMedium.copyWith(color: context.ssPrimary)),
          if (reveal != null) ...[
            const SizedBox(height: 12),
            RomanticGlassCard(
              padding: const EdgeInsets.all(12),
              child: Text(
                reveal['is_draw'] == true
                    ? 'Round ${reveal['round']}: Draw!'
                    : 'Round ${reveal['round']} Winner: ${reveal['winner'] == uid ? 'You' : 'Partner'}',
                style: AppTypography.titleMedium.copyWith(color: context.ssPrimary),
              ),
            ),
          ],
          if (history.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: history
                  .map((h) => Chip(
                        label: Text(
                          'R${h['round']}: ${h['is_draw'] == true ? 'Draw' : (h['winner'] == uid ? 'Won' : 'Lost')}',
                          style: AppTypography.caption,
                        ),
                      ))
                  .toList(),
            ),
          ],
          const SizedBox(height: 24),
          if (myChoice != null)
            Text('Locked in: $myChoice (waiting for partner)', style: AppTypography.bodyMedium)
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: const [
                ('rock', '🪨 Rock'),
                ('paper', '📄 Paper'),
                ('scissors', '✂️ Scissors'),
              ]
                  .map((pair) => ElevatedButton(onPressed: () => _sendMove({'choice': pair.$1}), child: Text(pair.$2)))
                  .toList(),
            ),
        ],
      );
    }

    if (gtype == 'connect_four') {
      final grid = (st['grid'] as List? ?? []).map((r) => (r as List).cast<String>()).toList();
      final winCells = (st['winning_cells'] as List? ?? []).map((c) => (c as List).cast<int>()).toList();
      return Column(
        children: [
          Row(
            children: List.generate(
              7,
              (c) => Expanded(
                child: IconButton(
                  icon: const Icon(Icons.arrow_drop_down_circle_rounded),
                  onPressed: () => _sendMove({'col': c}),
                ),
              ),
            ),
          ),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, crossAxisSpacing: 4, mainAxisSpacing: 4),
              itemCount: 42,
              itemBuilder: (_, idx) {
                final r = idx ~/ 7;
                final c = idx % 7;
                final cell = r < grid.length ? grid[r][c] : '';
                final isWin = winCells.any((wc) => wc[0] == r && wc[1] == c);
                return Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: isWin ? Border.all(color: Colors.amber, width: 3) : null,
                    color: cell.isEmpty
                        ? context.ssSurfaceHigh
                        : (cell == uid ? AppColors.primaryLight : AppColors.secondaryDark),
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    if (gtype == 'memory_match') {
      final cards = (st['cards'] as List? ?? []).cast<String>();
      final matched = (st['matched'] as List? ?? []).cast<bool>();
      final flipped = (st['flipped'] as List? ?? []).cast<int>();
      return GridView.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 8, mainAxisSpacing: 8),
        itemCount: cards.length,
        itemBuilder: (_, i) {
          final show = matched[i] || flipped.contains(i);
          return InkWell(
            onTap: () => _sendMove({'card_index': i}),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: show ? context.ssPrimary.withValues(alpha: 0.2) : context.ssSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: matched[i] ? AppColors.success : context.ssBorder),
              ),
              child: Center(
                child: Text(show ? cards[i] : '?', style: const TextStyle(fontSize: 26)),
              ),
            ),
          );
        },
      );
    }

    if (gtype == 'jigsaw_puzzle') {
      return JigsawBoardWidget(state: st, session: _sess, uid: uid, onMove: _sendMove);
    }

    if (gtype == 'ludo') {
      return LudoBoardWidget(state: st, session: _sess, uid: uid, onMove: _sendMove);
    }

    if (gtype == 'dots_and_boxes') {
      return DotsAndBoxesWidget(state: st, uid: uid, onMove: _sendMove);
    }

    return DrawAndGuessWidget(state: st, uid: uid, onMove: _sendMove);
  }
}
