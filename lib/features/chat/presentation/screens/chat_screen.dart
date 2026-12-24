import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/services/app_config_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/models/chat_message.dart';
import '../widgets/love_effects_overlay.dart';
import 'call_screen.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final Uuid _uuid = const Uuid();

  List<ChatMessage> _messages = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  bool _isSearching = false;
  String _searchQuery = '';
  ChatMessage? _replyingTo;
  ChatMessage? _editingMsg;
  bool _partnerTyping = false;
  bool _partnerOnline = false;
  String _partnerLastSeen = '';
  int _unreadCount = 0;
  bool _isPollingChat = false;
  LoveEffectSpec? _activeEffect;
  String? _activeEffectText;
  Timer? _pollingTimer;
  Timer? _typingDebounce;

  // Voice recording & playback state
  bool _isRecording = false;
  int _recordingSeconds = 0;
  Timer? _recordTimer;
  String? _recordedFilePath;
  String? _playingMsgId;
  bool _isAudioPlaying = false;
  Duration _audioPos = Duration.zero;
  Duration _audioDur = Duration.zero;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _playerPosSub;
  StreamSubscription<Duration?>? _playerDurSub;

  // Upload progress & cancel
  bool _isUploadingMedia = false;
  bool _uploadCancelled = false;
  double _uploadProgress = 0.0;

  // Incoming call banner
  Map<String, dynamic>? _incomingCall;

  static const List<String> _quickEmojis = [
    '❤️',
    '🥰',
    '😘',
    '🔥',
    '✨',
    '🌹',
    '🫂',
    '🥺',
  ];

  @override
  void initState() {
    super.initState();
    AppConfigService.instance.sync();
    _initAudioListeners();
    _loadCachedMessages().then((_) => _fetchMessages());
    _startPolling();
  }

  void _initAudioListeners() {
    _playerStateSub = _audioPlayer.playerStateStream.listen((st) {
      if (!mounted) return;
      final completed = st.processingState == ProcessingState.completed;
      setState(() {
        _isAudioPlaying = st.playing && !completed;
        if (completed) {
          _audioPos = Duration.zero;
          _playingMsgId = null;
        }
      });
    });
    _playerPosSub = _audioPlayer.positionStream.listen((pos) {
      if (mounted) setState(() => _audioPos = pos);
    });
    _playerDurSub = _audioPlayer.durationStream.listen((dur) {
      if (mounted && dur != null) setState(() => _audioDur = dur);
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _typingDebounce?.cancel();
    _recordTimer?.cancel();
    _playerStateSub?.cancel();
    _playerPosSub?.cancel();
    _playerDurSub?.cancel();
    _audioPlayer.dispose();
    _audioRecorder.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _startPolling() {
    _pollingTimer = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      _fetchMessages(isBackground: true);
      _pollActiveCall();
    });
  }

  bool _isNearBottom() {
    if (!_scrollCtrl.hasClients) return true;
    final pos = _scrollCtrl.position;
    return (pos.maxScrollExtent - pos.pixels) < 140;
  }

  void _playLoveEffect(LoveEffectSpec spec, {String? text}) {
    if (!mounted) return;
    setState(() {
      _activeEffect = spec;
      _activeEffectText = text;
    });
  }

  Future<void> _checkIncomingLoveEffects(String userId, List<ChatMessage> msgs) async {
    final withEffects = msgs
        .where((m) => m.senderId != userId && (m.effectId ?? '').isNotEmpty)
        .toList();
    if (withEffects.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = 'soulsync_played_effects_$userId';
    final played = prefs.getStringList(key) ?? <String>[];
    final unseen = withEffects.where((m) => !played.contains(m.id)).toList();
    if (unseen.isEmpty) return;
    final target = unseen.last;
    played.addAll(unseen.map((m) => m.id));
    final trimmed = played.length > 200 ? played.sublist(played.length - 200) : played;
    await prefs.setStringList(key, trimmed);
    final spec = findLoveEffect(target.effectId);
    if (spec != null) {
      _playLoveEffect(spec, text: target.content);
    }
  }

  Future<void> _loadCachedMessages() async {
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('chat_cache_${user.coupleId}');
      if (raw != null && mounted) {
        final list = (jsonDecode(raw) as List<dynamic>)
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          setState(() => _messages = list);
          _scrollToBottom();
        }
      }
    } catch (_) {}
  }

  Future<void> _saveCachedMessages(String coupleId, List<ChatMessage> msgs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final toCache = msgs.length > 60 ? msgs.sublist(msgs.length - 60) : msgs;
      await prefs.setString(
        'chat_cache_$coupleId',
        jsonEncode(toCache.map((m) => m.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _fetchMessages({bool isBackground = false}) async {
    if (_isPollingChat) return;
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    _isPollingChat = true;
    final coupleId = user.coupleId!;
    if (!isBackground && _messages.isEmpty) setState(() => _isLoading = true);

    try {
      final wasNearBottom = _isNearBottom();
      final qParam = _searchQuery.isNotEmpty
          ? '&query=${Uri.encodeComponent(_searchQuery)}'
          : '';
      final res = await http
          .get(
            Uri.parse(
              '${AuthNotifier.apiBaseUrl}/api/chat/messages?couple_id=${Uri.encodeComponent(coupleId)}&limit=50$qParam',
            ),
            headers: AuthNotifier.authHeaders(),
          )
          .timeout(const Duration(seconds: 25));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final rawList = data['messages'] as List<dynamic>? ?? [];
        final serverMsgs = rawList
            .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
            .toList();
        final serverClientIds = serverMsgs
            .map((m) => m.clientMsgId)
            .whereType<String>()
            .toSet();
        final pendingOrFailed = _messages
            .where((m) =>
                (m.isSending || m.isFailed) &&
                (m.clientMsgId == null || !serverClientIds.contains(m.clientMsgId)))
            .toList();
        final merged = [...serverMsgs, ...pendingOrFailed]
          ..sort((a, b) {
            final cmp = a.createdAt.compareTo(b.createdAt);
            return cmp != 0 ? cmp : a.id.compareTo(b.id);
          });

        if (mounted) {
          final hadNew = serverMsgs.length >
              _messages.where((m) => !m.isFailed && !m.isSending).length;
          final hasUnreadFromPartner = serverMsgs.any(
            (m) => m.senderId != user.id && !m.isRead,
          );
          setState(() {
            _messages = merged;
            _hasMore = data['has_more'] == true;
            _unreadCount = (data['unread_count'] as num?)?.toInt() ?? 0;
          });
          if (!isBackground || (hadNew && wasNearBottom)) {
            _scrollToBottom();
          }
          if (hasUnreadFromPartner) {
            _markRead(coupleId);
          }
          if (!isBackground || hadNew) {
            await _checkIncomingLoveEffects(user.id, serverMsgs);
          }
          if (_searchQuery.isEmpty) {
            await _saveCachedMessages(coupleId, serverMsgs);
          }
        }
      }

      final statusRes = await http
          .get(
            Uri.parse(
              '${AuthNotifier.apiBaseUrl}/api/chat/status?couple_id=${Uri.encodeComponent(coupleId)}',
            ),
            headers: AuthNotifier.authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (statusRes.statusCode == 200) {
        final stData = jsonDecode(statusRes.body) as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            _partnerTyping = stData['partner_typing'] == true;
            _partnerOnline = stData['partner_online'] == true;
            _partnerLastSeen = (stData['partner_last_seen'] as String?) ?? '';
          });
        }
      }
    } catch (_) {
    } finally {
      _isPollingChat = false;
      if (!isBackground && mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_isLoadingMore || !_hasMore || _messages.isEmpty) return;
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;
    final oldest = _messages.firstWhere(
      (m) => !m.isFailed,
      orElse: () => _messages.first,
    );
    setState(() => _isLoadingMore = true);
    try {
      final res = await http
          .get(
            Uri.parse(
              '${AuthNotifier.apiBaseUrl}/api/chat/messages?couple_id=${Uri.encodeComponent(user.coupleId!)}&limit=40&before=${Uri.encodeComponent(oldest.id)}',
            ),
            headers: AuthNotifier.authHeaders(),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && mounted) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final older = (data['messages'] as List<dynamic>? ?? [])
            .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
            .toList();
        final existingIds = _messages.map((m) => m.id).toSet();
        final uniqueOlder = older.where((m) => !existingIds.contains(m.id)).toList();
        setState(() {
          _messages = [...uniqueOlder, ..._messages];
          _hasMore = data['has_more'] == true;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _markRead(String coupleId) async {
    try {
      await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/chat/read'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'couple_id': coupleId}),
      );
    } catch (_) {}
  }

  Future<void> _pollActiveCall() async {
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;
    try {
      final res = await http
          .get(
            Uri.parse(
              '${AuthNotifier.apiBaseUrl}/api/calls/active?couple_id=${Uri.encodeComponent(user.coupleId!)}',
            ),
            headers: AuthNotifier.authHeaders(),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 && mounted) {
        final call = jsonDecode(res.body)['call'] as Map<String, dynamic>?;
        final isIncomingRinging = call != null &&
            call['status'] == 'ringing' &&
            call['caller_id'] != user.id;
        setState(() => _incomingCall = isIncomingRinging ? call : null);
      }
    } catch (_) {}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onComposerChanged(String val) {
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;
    _typingDebounce?.cancel();
    _sendTyping(user.coupleId!, val.trim().isNotEmpty);
    _typingDebounce = Timer(const Duration(seconds: 3), () {
      _sendTyping(user.coupleId!, false);
    });
  }

  Future<void> _sendTyping(String coupleId, bool isTyping) async {
    try {
      await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/chat/typing'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'couple_id': coupleId, 'is_typing': isTyping}),
      );
    } catch (_) {}
  }

  Future<void> _sendMessage({
    String? overrideContent,
    String mediaType = 'text',
    String? mediaUrl,
    String? effectId,
    String? voiceDuration,
    ChatMessage? retryTarget,
  }) async {
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;
    final coupleId = user.coupleId!;

    if (_editingMsg != null) {
      await _submitEditMessage();
      return;
    }

    final text = (overrideContent ?? _msgCtrl.text).trim();
    if (text.isEmpty && mediaUrl == null && (effectId ?? '').isEmpty) return;

    if (retryTarget == null && overrideContent == null) _msgCtrl.clear();
    HapticFeedback.lightImpact();

    final clientMsgId = retryTarget?.clientMsgId ?? _uuid.v4();
    final optimistic = retryTarget?.copyWith(isSending: true, isFailed: false) ??
        ChatMessage(
          id: 'local_$clientMsgId',
          clientMsgId: clientMsgId,
          coupleId: coupleId,
          senderId: user.id,
          senderName: user.displayName,
          content: text,
          mediaType: mediaType,
          mediaUrl: mediaUrl,
          effectId: effectId,
          voiceDuration: voiceDuration,
          replyToId: _replyingTo?.id,
          replyPreview: _replyingTo != null
              ? '${_replyingTo!.senderName}: ${_replyingTo!.content}'
              : null,
          isSending: true,
          delivered: false,
          createdAt: DateTime.now(),
        );

    setState(() {
      if (retryTarget != null) {
        final idx = _messages.indexWhere((m) => m.id == retryTarget.id);
        if (idx != -1) _messages[idx] = optimistic;
      } else {
        _messages.add(optimistic);
      }
      _replyingTo = null;
    });
    _scrollToBottom();
    _sendTyping(coupleId, false);

    try {
      final res = await http
          .post(
            Uri.parse('${AuthNotifier.apiBaseUrl}/api/chat/messages'),
            headers: AuthNotifier.authHeaders(),
            body: jsonEncode({
              'couple_id': coupleId,
              'client_msg_id': clientMsgId,
              'content': optimistic.content,
              'media_type': optimistic.mediaType,
              'media_url': optimistic.mediaUrl,
              'effect_id': optimistic.effectId,
              'voice_duration': optimistic.voiceDuration,
              'reply_to_id': optimistic.replyToId,
              'reply_preview': optimistic.replyPreview,
            }),
          )
          .timeout(const Duration(seconds: 25));

      if (res.statusCode == 200 || res.statusCode == 201) {
        final serverMsg =
            ChatMessage.fromJson(jsonDecode(res.body)['message'] as Map<String, dynamic>);
        if (mounted) {
          setState(() {
            final idx = _messages.indexWhere(
              (m) =>
                  m.id == optimistic.id ||
                  m.id == serverMsg.id ||
                  (optimistic.clientMsgId != null &&
                      m.clientMsgId == optimistic.clientMsgId),
            );
            if (idx != -1) {
              _messages[idx] = serverMsg;
            } else {
              _messages.add(serverMsg);
            }
            _messages.sort((a, b) {
              final cmp = a.createdAt.compareTo(b.createdAt);
              return cmp != 0 ? cmp : a.id.compareTo(b.id);
            });
          });
          _saveCachedMessages(
            coupleId,
            _messages.where((m) => !m.isFailed && !m.isSending).toList(),
          );
        }
      } else {
        _markLocalFailed(optimistic.id);
      }
    } catch (_) {
      _markLocalFailed(optimistic.id);
    }
  }

  void _markLocalFailed(String localId) {
    if (!mounted) return;
    setState(() {
      final idx = _messages.indexWhere((m) => m.id == localId);
      if (idx != -1) {
        _messages[idx] = _messages[idx].copyWith(
          isSending: false,
          isFailed: true,
          delivered: false,
        );
      }
    });
  }

  Future<void> _submitEditMessage() async {
    final target = _editingMsg;
    final newText = _msgCtrl.text.trim();
    if (target == null || newText.isEmpty) return;
    _msgCtrl.clear();
    setState(() => _editingMsg = null);

    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/chat/edit'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'message_id': target.id, 'content': newText}),
      );
      if (res.statusCode == 200 && mounted) {
        final updated =
            ChatMessage.fromJson(jsonDecode(res.body)['message'] as Map<String, dynamic>);
        setState(() {
          final idx = _messages.indexWhere((m) => m.id == target.id);
          if (idx != -1) _messages[idx] = updated;
        });
      }
    } catch (_) {}
  }

  Future<void> _pickAndSendImages({required bool fromCamera}) async {
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;

    if (fromCamera) {
      final cam = await Permission.camera.request();
      if (!cam.isGranted) {
        _showSnack('Camera permission denied. Enable it in Settings to take photos.');
        return;
      }
      final file = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 78,
      );
      if (file != null && mounted) await _previewAndUploadImages([file]);
    } else {
      final files = await _imagePicker.pickMultiImage(
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 78,
      );
      if (files.isNotEmpty && mounted) await _previewAndUploadImages(files.take(5).toList());
    }
  }

  Future<void> _previewAndUploadImages(List<XFile> files) async {
    final captionCtrl = TextEditingController();
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ssSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              files.length == 1
                  ? 'Preview Photo'
                  : 'Preview ${files.length} Photos',
              style: AppTypography.headlineSmall.copyWith(color: ctx.ssTextPrimary),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: files.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.file(File(files[i].path), fit: BoxFit.cover, width: 190),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: captionCtrl,
              decoration: const InputDecoration(
                hintText: 'Add an optional caption...',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Send'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (confirm != true || !mounted) {
      captionCtrl.dispose();
      return;
    }

    final caption = captionCtrl.text.trim();
    captionCtrl.dispose();
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;

    setState(() {
      _isUploadingMedia = true;
      _uploadCancelled = false;
      _uploadProgress = 0.1;
    });

    for (int i = 0; i < files.length; i++) {
      if (_uploadCancelled) break;
      try {
        final bytes = await File(files[i].path).readAsBytes();
        if (bytes.length > 650 * 1024) {
          _showSnack('Photo ${i + 1} exceeds 650 KB limit after compression.');
          continue;
        }
        if (mounted) {
          setState(() => _uploadProgress = (i + 0.5) / files.length);
        }
        final res = await http
            .post(
              Uri.parse('${AuthNotifier.apiBaseUrl}/api/chat/upload-media'),
              headers: AuthNotifier.authHeaders(),
              body: jsonEncode({
                'couple_id': user.coupleId,
                'media_type': 'image',
                'mime_type': 'image/jpeg',
                'data_base64': base64Encode(bytes),
              }),
            )
            .timeout(const Duration(seconds: 35));
        if (_uploadCancelled) break;
        if (res.statusCode == 201) {
          final mediaUrl = jsonDecode(res.body)['media_url'] as String;
          await _sendMessage(
            overrideContent: i == 0 && caption.isNotEmpty ? caption : '',
            mediaType: 'image',
            mediaUrl: mediaUrl,
          );
        } else {
          final err = jsonDecode(res.body)['error'] ?? 'Upload failed.';
          _showRetrySnack(err.toString(), () => _previewAndUploadImages([files[i]]));
        }
      } catch (_) {
        _showRetrySnack('Failed to upload photo ${i + 1}.', () => _previewAndUploadImages([files[i]]));
      }
    }

    if (mounted) {
      setState(() {
        _isUploadingMedia = false;
        _uploadProgress = 0;
      });
    }
  }

  Future<void> _toggleVoiceRecording() async {
    if (_isRecording) {
      await _stopRecording(sendNow: false);
      return;
    }
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      _showSnack('Microphone permission is required to record voice notes.');
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final outPath =
          '${dir.path}/soulsync_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 22050),
        path: outPath,
      );
      setState(() {
        _isRecording = true;
        _recordingSeconds = 0;
        _recordedFilePath = outPath;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordingSeconds++);
        if (_recordingSeconds >= 120) {
          _stopRecording(sendNow: false);
        }
      });
    } catch (e) {
      _showSnack('Could not start recording: $e');
    }
  }

  Future<void> _stopRecording({bool sendNow = false}) async {
    _recordTimer?.cancel();
    String? path;
    try {
      path = await _audioRecorder.stop();
    } catch (_) {}
    final durSec = _recordingSeconds;
    if (mounted) setState(() => _isRecording = false);
    path ??= _recordedFilePath;
    if (path == null || durSec < 1) {
      _recordedFilePath = null;
      return;
    }
    if (sendNow) {
      await _uploadAndSendVoice(path, durSec);
    } else if (mounted) {
      await _showVoicePreviewDialog(path, durSec);
    }
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    try {
      await _audioRecorder.stop();
    } catch (_) {}
    if (_recordedFilePath != null) {
      try {
        await File(_recordedFilePath!).delete();
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordingSeconds = 0;
        _recordedFilePath = null;
      });
    }
  }

  Future<void> _showVoicePreviewDialog(String filePath, int durSec) async {
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send Voice Message?'),
        content: Text('Recorded duration: ${_formatSeconds(durSec)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Discard'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Send Voice'),
          ),
        ],
      ),
    );
    if (send == true) {
      await _uploadAndSendVoice(filePath, durSec);
    }
  }

  Future<void> _uploadAndSendVoice(String filePath, int durSec) async {
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) return;
    setState(() {
      _isUploadingMedia = true;
      _uploadCancelled = false;
      _uploadProgress = 0.35;
    });
    try {
      final bytes = await File(filePath).readAsBytes();
      if (bytes.length > 1536 * 1024) {
        _showSnack('Voice note exceeds 1.5 MB limit.');
        return;
      }
      final res = await http
          .post(
            Uri.parse('${AuthNotifier.apiBaseUrl}/api/chat/upload-media'),
            headers: AuthNotifier.authHeaders(),
            body: jsonEncode({
              'couple_id': user.coupleId,
              'media_type': 'voice',
              'mime_type': 'audio/m4a',
              'data_base64': base64Encode(bytes),
            }),
          )
          .timeout(const Duration(seconds: 35));
      if (res.statusCode == 201 && !_uploadCancelled) {
        final mediaUrl = jsonDecode(res.body)['media_url'] as String;
        await _sendMessage(
          overrideContent: 'Voice message (${_formatSeconds(durSec)})',
          mediaType: 'voice',
          mediaUrl: mediaUrl,
          voiceDuration: _formatSeconds(durSec),
        );
      } else {
        _showRetrySnack('Voice upload failed.', () => _uploadAndSendVoice(filePath, durSec));
      }
    } catch (_) {
      _showRetrySnack('Unable to upload voice note.', () => _uploadAndSendVoice(filePath, durSec));
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingMedia = false;
          _uploadProgress = 0;
        });
      }
    }
  }

  Future<void> _playOrPauseVoice(ChatMessage msg) async {
    final token = AuthNotifier.authHeaders()['Authorization']?.replaceFirst('Bearer ', '');
    final url = msg.resolvedMediaUrl(AuthNotifier.apiBaseUrl, token);
    if (url == null) {
      _showSnack('Audio clip unavailable.');
      return;
    }
    try {
      if (_playingMsgId == msg.id) {
        if (_isAudioPlaying) {
          await _audioPlayer.pause();
        } else {
          await _audioPlayer.play();
        }
        return;
      }
      setState(() {
        _playingMsgId = msg.id;
        _audioPos = Duration.zero;
      });
      await _audioPlayer.setUrl(url);
      await _audioPlayer.play();
    } catch (_) {
      _showSnack('Unable to play voice message.');
    }
  }

  void _showAttachmentMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.ssSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Share With Partner',
              style: AppTypography.headlineSmall.copyWith(color: ctx.ssTextPrimary),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _AttachmentAction(
                  icon: Icons.camera_alt_rounded,
                  label: 'Camera',
                  color: AppColors.pulseLove,
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickAndSendImages(fromCamera: true);
                  },
                ),
                _AttachmentAction(
                  icon: Icons.photo_library_rounded,
                  label: 'Gallery',
                  color: ctx.ssPrimary,
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickAndSendImages(fromCamera: false);
                  },
                ),
                _AttachmentAction(
                  icon: Icons.mic_rounded,
                  label: 'Voice',
                  color: AppColors.pulseKiss,
                  onTap: () {
                    Navigator.pop(ctx);
                    _toggleVoiceRecording();
                  },
                ),
                _AttachmentAction(
                  icon: Icons.auto_awesome_rounded,
                  label: 'Love Effects',
                  color: AppColors.primaryLight,
                  onTap: () {
                    Navigator.pop(ctx);
                    _showLoveEffectsSheet();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showLoveEffectsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ssSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => LoveEffectsPickerSheet(
        onSend: (spec, note) {
          _playLoveEffect(spec, text: note);
          _sendMessage(
            overrideContent: note.isNotEmpty ? note : spec.name,
            mediaType: 'love_effect',
            effectId: spec.id,
          );
        },
      ),
    );
  }

  Future<void> _toggleReaction(ChatMessage msg, String emoji) async {
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/chat/reactions'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'message_id': msg.id, 'emoji': emoji}),
      );
      if (res.statusCode == 200) await _fetchMessages(isBackground: true);
    } catch (_) {}
  }

  Future<void> _deleteMessage(ChatMessage msg, String mode) async {
    try {
      final res = await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/chat/delete'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({'message_id': msg.id, 'mode': mode}),
      );
      if (res.statusCode == 200 && mounted) {
        if (mode == 'for_me') {
          setState(() => _messages.removeWhere((m) => m.id == msg.id));
        } else {
          await _fetchMessages(isBackground: true);
        }
      }
    } catch (_) {}
  }

  void _showMessageActions(ChatMessage msg, bool isMe) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.ssSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: _quickEmojis.map((emoji) {
                  return InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _toggleReaction(msg, emoji);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(emoji, style: const TextStyle(fontSize: 26)),
                    ),
                  );
                }).toList(),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.reply_rounded),
                title: const Text('Reply'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _editingMsg = null;
                    _replyingTo = msg;
                  });
                },
              ),
              if (msg.content.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text('Copy Text'),
                  onTap: () {
                    Navigator.pop(ctx);
                    Clipboard.setData(ClipboardData(text: msg.content));
                    _showSnack('Copied to clipboard');
                  },
                ),
              if (isMe && msg.mediaType == 'text' && !msg.deletedForEveryone)
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: const Text('Edit Message'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _replyingTo = null;
                      _editingMsg = msg;
                      _msgCtrl.text = msg.content;
                    });
                  },
                ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Delete for Me'),
                onTap: () {
                  Navigator.pop(ctx);
                  _deleteMessage(msg, 'for_me');
                },
              ),
              if (isMe && !msg.deletedForEveryone)
                ListTile(
                  leading: const Icon(Icons.delete_forever_rounded, color: AppColors.error),
                  title: const Text('Delete for Everyone', style: TextStyle(color: AppColors.error)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _deleteMessage(msg, 'for_everyone');
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openCall(String callType, {Map<String, dynamic>? incoming}) {
    final user = ref.read(currentUserProvider);
    if (user == null || !user.isConnectedToPartner) {
      _showSnack('Connect with your partner first to start a call.');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CallScreen(
          coupleId: user.coupleId!,
          partnerName: user.partnerName ?? 'Partner',
          callType: callType,
          incomingCall: incoming,
        ),
      ),
    );
  }

  void _openFullScreenImage(String imageUrl) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          body: Center(
            child: InteractiveViewer(
              minScale: 0.7,
              maxScale: 4.0,
              child: Image.network(imageUrl, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showRetrySnack(String msg, VoidCallback onRetry) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        action: SnackBarAction(label: 'Retry', onPressed: onRetry),
      ),
    );
  }

  String _formatSeconds(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _dateLabel(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(local.year, local.month, local.day);
    if (d == today) return 'Today';
    if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('MMM d, y').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final partnerName = user?.partnerName ?? 'Partner';
    final token = AuthNotifier.authHeaders()['Authorization']?.replaceFirst('Bearer ', '');

    return Scaffold(
      backgroundColor: context.ssBg,
      appBar: AppBar(
        backgroundColor: context.ssSurface,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: context.ssTextPrimary, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: _isSearching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                style: TextStyle(color: context.ssTextPrimary),
                decoration: InputDecoration(
                  hintText: 'Search chat messages...',
                  filled: false,
                  border: InputBorder.none,
                  suffixIcon: IconButton(
                    icon: Icon(Icons.close, size: 18, color: context.ssTextSecondary),
                    onPressed: () {
                      setState(() {
                        _isSearching = false;
                        _searchQuery = '';
                        _searchCtrl.clear();
                      });
                      _fetchMessages();
                    },
                  ),
                ),
                onSubmitted: (v) {
                  setState(() => _searchQuery = v.trim());
                  _fetchMessages();
                },
              )
            : Row(
                children: [
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: context.ssPrimary.withValues(alpha: 0.16),
                        child: Text(
                          partnerName.isNotEmpty ? partnerName[0].toUpperCase() : 'P',
                          style: TextStyle(color: context.ssPrimary, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: _partnerOnline
                                ? AppColors.success
                                : context.ssTextHint.withValues(alpha: 0.7),
                            shape: BoxShape.circle,
                            border: Border.all(color: context.ssSurface, width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          partnerName,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleMedium.copyWith(color: context.ssTextPrimary),
                        ),
                        Text(
                          _partnerTyping
                              ? 'typing...'
                              : (_partnerOnline
                                  ? 'Online'
                                  : (_partnerLastSeen.isNotEmpty &&
                                          _partnerLastSeen != 'Hidden' &&
                                          _partnerLastSeen != 'Recently'
                                      ? 'Offline'
                                      : 'Offline')),
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.w600,
                            color: _partnerTyping
                                ? context.ssAccent
                                : (_partnerOnline ? AppColors.success : context.ssTextSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        actions: [
          if (!_isSearching) ...[
            IconButton(
              tooltip: 'Voice Call',
              icon: Icon(Icons.call_rounded, color: context.ssPrimary, size: 21),
              onPressed: () => _openCall('voice'),
            ),
            IconButton(
              tooltip: 'Video Call',
              icon: Icon(Icons.videocam_rounded, color: context.ssPrimary, size: 22),
              onPressed: () => _openCall('video'),
            ),
            IconButton(
              tooltip: 'Search',
              icon: Icon(Icons.search_rounded, color: context.ssTextPrimary, size: 21),
              onPressed: () => setState(() => _isSearching = true),
            ),
            IconButton(
              tooltip: 'Call History',
              icon: Icon(Icons.history_rounded, color: context.ssTextSecondary, size: 21),
              onPressed: () {
                if (user?.coupleId != null) {
                  showCallHistorySheet(
                    context,
                    coupleId: user!.coupleId!,
                    currentUserId: user.id,
                  );
                }
              },
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          if (_incomingCall != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: AppColors.secondaryContainerDark,
              child: Row(
                children: [
                  const Icon(Icons.ring_volume_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Incoming ${_incomingCall!['call_type']} call from $partnerName',
                      style: AppTypography.titleMedium.copyWith(color: Colors.white),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => _openCall(
                      _incomingCall!['call_type']?.toString() ?? 'voice',
                      incoming: _incomingCall,
                    ),
                    child: const Text('Answer'),
                  ),
                ],
              ),
            ),

          if (_isUploadingMedia)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: context.ssSurfaceHigh,
              child: Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: _uploadProgress > 0 ? _uploadProgress : null,
                      color: context.ssPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  TextButton(
                    onPressed: () => setState(() => _uploadCancelled = true),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),

          Expanded(
            child: Stack(
              children: [
                _isLoading
                    ? Center(child: CircularProgressIndicator(color: context.ssPrimary))
                    : RefreshIndicator(
                        onRefresh: () => _fetchMessages(isBackground: false),
                        child: _messages.isEmpty
                            ? ListView(
                                children: [
                                  const SizedBox(height: 120),
                                  Center(
                                    child: Column(
                                      children: [
                                        Icon(Icons.favorite_border_rounded, size: 48, color: context.ssPrimary),
                                        const SizedBox(height: 12),
                                        Text(
                                          _searchQuery.isNotEmpty
                                              ? 'No messages match "$_searchQuery"'
                                              : 'Your private conversation starts here',
                                          style: AppTypography.bodyMedium.copyWith(color: context.ssTextSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                controller: _scrollCtrl,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                itemCount: _messages.length + (_hasMore ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (_hasMore && index == 0) {
                                    return Center(
                                      child: TextButton(
                                        onPressed: _isLoadingMore ? null : _loadOlderMessages,
                                        child: Text(
                                          _isLoadingMore ? 'Loading...' : 'Load earlier messages',
                                        ),
                                      ),
                                    );
                                  }
                                  final msgIdx = _hasMore ? index - 1 : index;
                                  final msg = _messages[msgIdx];
                                  final isMe = msg.senderId == user?.id;
                                  final prev = msgIdx > 0 ? _messages[msgIdx - 1] : null;
                                  final showDateSep = prev == null ||
                                      _dateLabel(prev.createdAt) != _dateLabel(msg.createdAt);
                                  final effectSpec = findLoveEffect(msg.effectId);

                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      if (showDateSep)
                                        Center(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(vertical: 10),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: context.ssSurfaceHigh,
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                _dateLabel(msg.createdAt),
                                                style: AppTypography.caption.copyWith(color: context.ssTextSecondary),
                                              ),
                                            ),
                                          ),
                                        ),
                                      Align(
                                        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                                        child: _MessageBubble(
                                          message: msg,
                                          isMe: isMe,
                                          effectSpec: effectSpec,
                                          resolvedMediaUrl: msg.resolvedMediaUrl(AuthNotifier.apiBaseUrl, token),
                                          isPlayingVoice: _playingMsgId == msg.id && _isAudioPlaying,
                                          audioProgress: _playingMsgId == msg.id && _audioDur.inMilliseconds > 0
                                              ? (_audioPos.inMilliseconds / _audioDur.inMilliseconds).clamp(0.0, 1.0)
                                              : 0.0,
                                          onTapImage: (url) => _openFullScreenImage(url),
                                          onTapEffect: effectSpec == null
                                              ? null
                                              : () => _playLoveEffect(effectSpec, text: msg.content),
                                          onToggleVoice: () => _playOrPauseVoice(msg),
                                          onSeekVoice: (v) async {
                                            if (_playingMsgId == msg.id && _audioDur.inMilliseconds > 0) {
                                              await _audioPlayer.seek(
                                                Duration(milliseconds: (v * _audioDur.inMilliseconds).round()),
                                              );
                                            }
                                          },
                                          onRetry: () => _sendMessage(retryTarget: msg),
                                          onLongPress: () => _showMessageActions(msg, isMe),
                                          onReply: () => setState(() => _replyingTo = msg),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                      ),
                if (_activeEffect != null)
                  Positioned.fill(
                    child: LoveEffectsOverlay(
                      effect: _activeEffect!,
                      messageText: _activeEffectText,
                      onFinished: () {
                        if (mounted) setState(() => _activeEffect = null);
                      },
                    ),
                  ),
              ],
            ),
          ),

          if (_replyingTo != null || _editingMsg != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: context.ssSurfaceHigh,
              child: Row(
                children: [
                  Icon(
                    _editingMsg != null ? Icons.edit_rounded : Icons.reply_rounded,
                    size: 16,
                    color: context.ssPrimary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _editingMsg != null
                          ? 'Editing: ${_editingMsg!.content}'
                          : 'Replying to ${_replyingTo!.senderName}: ${_replyingTo!.content}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(color: context.ssTextPrimary),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() {
                      _replyingTo = null;
                      _editingMsg = null;
                      _msgCtrl.clear();
                    }),
                  ),
                ],
              ),
            ),

          // Composer Dock
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: BoxDecoration(
              color: context.ssSurface,
              border: Border(top: BorderSide(color: context.ssBorder)),
            ),
            child: SafeArea(
              top: false,
              child: _isRecording
                  ? Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                          onPressed: _cancelRecording,
                        ),
                        Expanded(
                          child: Text(
                            'Recording voice note • ${_formatSeconds(_recordingSeconds)}',
                            style: AppTypography.titleMedium.copyWith(color: context.ssPrimary),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _stopRecording(sendNow: true),
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: const Text('Send'),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        IconButton(
                          icon: Icon(Icons.add_circle_outline_rounded, color: context.ssPrimary),
                          onPressed: _showAttachmentMenu,
                        ),
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            onChanged: _onComposerChanged,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                            decoration: InputDecoration(
                              hintText: _unreadCount > 0
                                  ? 'Message $partnerName...'
                                  : 'Whisper something sweet...',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          icon: Icon(Icons.mic_rounded, color: context.ssSecondary),
                          onPressed: _toggleVoiceRecording,
                        ),
                        CircleAvatar(
                          backgroundColor: context.ssPrimary,
                          child: IconButton(
                            icon: Icon(
                              _editingMsg != null ? Icons.check_rounded : Icons.send_rounded,
                              color: context.ssOnPrimary,
                              size: 19,
                            ),
                            onPressed: () => _sendMessage(),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isMe,
    this.effectSpec,
    required this.resolvedMediaUrl,
    required this.isPlayingVoice,
    required this.audioProgress,
    required this.onTapImage,
    this.onTapEffect,
    required this.onToggleVoice,
    required this.onSeekVoice,
    required this.onRetry,
    required this.onLongPress,
    required this.onReply,
  });

  final ChatMessage message;
  final bool isMe;
  final LoveEffectSpec? effectSpec;
  final String? resolvedMediaUrl;
  final bool isPlayingVoice;
  final double audioProgress;
  final ValueChanged<String> onTapImage;
  final VoidCallback? onTapEffect;
  final VoidCallback onToggleVoice;
  final ValueChanged<double> onSeekVoice;
  final VoidCallback onRetry;
  final VoidCallback onLongPress;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final textColor = isMe ? Colors.white : context.ssTextPrimary;
    final timeStr = DateFormat('h:mm a').format(message.createdAt.toLocal());

    return GestureDetector(
      onLongPress: onLongPress,
      onDoubleTap: onReply,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (message.replyPreview != null)
              Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: context.ssSurfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.ssBorder),
                ),
                child: Text(
                  '↩ ${message.replyPreview!}',
                  style: AppTypography.caption.copyWith(
                    color: context.ssTextSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            Container(
              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: isMe ? AppColors.romanticGradient : null,
                color: isMe ? null : context.ssSurface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isMe ? 18 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 18),
                ),
                border: isMe ? null : Border.all(color: context.ssBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (effectSpec != null)
                    GestureDetector(
                      onTap: onTapEffect,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: isMe ? 0.18 : 0.06),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(effectSpec!.emoji, style: const TextStyle(fontSize: 20)),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${effectSpec!.name} • Tap to replay',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (message.mediaType == 'image' && resolvedMediaUrl != null) ...[
                    GestureDetector(
                      onTap: () => onTapImage(resolvedMediaUrl!),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          resolvedMediaUrl!,
                          height: 185,
                          width: 220,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            height: 120,
                            width: 200,
                            color: context.ssSurfaceHigh,
                            child: const Center(child: Icon(Icons.broken_image_rounded)),
                          ),
                        ),
                      ),
                    ),
                    if (message.content.isNotEmpty) const SizedBox(height: 6),
                  ],
                  if (message.mediaType == 'voice') ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(
                            isPlayingVoice ? Icons.pause_circle_filled : Icons.play_circle_filled,
                            color: textColor,
                            size: 32,
                          ),
                          onPressed: onToggleVoice,
                        ),
                        SizedBox(
                          width: 125,
                          child: Slider(
                            value: audioProgress,
                            activeColor: textColor,
                            inactiveColor: textColor.withValues(alpha: 0.3),
                            onChanged: onSeekVoice,
                          ),
                        ),
                        Text(
                          message.voiceDuration ?? '00:00',
                          style: AppTypography.caption.copyWith(color: textColor),
                        ),
                      ],
                    ),
                  ],
                  if (message.content.isNotEmpty && message.mediaType != 'voice')
                    Text(
                      message.content,
                      style: AppTypography.bodyMedium.copyWith(
                        color: textColor,
                        fontStyle: message.deletedForEveryone ? FontStyle.italic : FontStyle.normal,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (message.editedAt != null)
                        Text(
                          'edited • ',
                          style: AppTypography.caption.copyWith(
                            color: textColor.withValues(alpha: 0.72),
                            fontSize: 10,
                          ),
                        ),
                      Text(
                        timeStr,
                        style: AppTypography.caption.copyWith(
                          color: textColor.withValues(alpha: 0.78),
                          fontSize: 10,
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 4),
                        if (message.isSending)
                          Icon(Icons.schedule_rounded, size: 13, color: textColor.withValues(alpha: 0.78))
                        else if (message.isFailed)
                          GestureDetector(
                            onTap: onRetry,
                            child: const Text(
                              ' • Retry',
                              style: TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          )
                        else
                          Icon(
                            (message.isRead || message.delivered)
                                ? Icons.done_all_rounded
                                : Icons.done_rounded,
                            size: 14,
                            color: message.isRead
                                ? const Color(0xFF7BE7FF)
                                : textColor.withValues(alpha: 0.78),
                          ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (message.reactions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 4,
                  children: message.reactions.entries.map((e) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: context.ssSurfaceHigh,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: context.ssBorder),
                      ),
                      child: Text('${e.key} ${e.value.length}', style: const TextStyle(fontSize: 11)),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AttachmentAction extends StatelessWidget {
  const _AttachmentAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 6),
          Text(label, style: AppTypography.caption.copyWith(color: context.ssTextPrimary)),
        ],
      ),
    );
  }
}
