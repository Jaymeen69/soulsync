import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Zero-cost WebRTC Voice & Video Call Screen using public Google STUN +
/// SoulSync Render REST signaling.
/// Note: Without a paid TURN relay server (strict ₹0 budget), P2P media may fail
/// across symmetric carrier CGNATs; signaling & call history remain fully functional.
class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.coupleId,
    required this.partnerName,
    required this.callType, // 'voice' or 'video'
    this.incomingCall,
  });

  final String coupleId;
  final String partnerName;
  final String callType;
  final Map<String, dynamic>? incomingCall;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;

  String? _callId;
  String _callStatus = 'connecting'; // connecting, ringing, connected, ended, failed
  String? _errorNote;
  bool _micMuted = false;
  bool _speakerOn = true;
  bool _cameraEnabled = true;
  bool _isFrontCamera = true;
  bool _remoteDescSet = false;
  int _appliedIceCount = 0;

  Timer? _pollTimer;
  Timer? _durationTimer;
  int _elapsedSeconds = 0;
  bool _ending = false;

  bool get _isVideo => widget.callType == 'video';
  bool get _isIncoming => widget.incomingCall != null;

  @override
  void initState() {
    super.initState();
    _cameraEnabled = _isVideo;
    _speakerOn = _isVideo;
    _initCall();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _durationTimer?.cancel();
    _cleanupMedia();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  Future<void> _cleanupMedia() async {
    try {
      _localStream?.getTracks().forEach((t) => t.stop());
      await _localStream?.dispose();
      await _peerConnection?.close();
    } catch (_) {}
  }

  Future<bool> _ensurePermissions() async {
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) return false;
    if (_isVideo) {
      final cam = await Permission.camera.request();
      if (!cam.isGranted) return false;
    }
    return true;
  }

  Future<void> _initCall() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();

    final granted = await _ensurePermissions();
    if (!granted) {
      if (mounted) {
        setState(() {
          _callStatus = 'failed';
          _errorNote = _isVideo
              ? 'Microphone and camera permissions are required for video calls.'
              : 'Microphone permission is required for voice calls.';
        });
      }
      return;
    }

    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': _isVideo
            ? {'facingMode': 'user', 'width': 640, 'height': 480}
            : false,
      });
      _localRenderer.srcObject = _localStream;

      _peerConnection = await createPeerConnection({
        'iceServers': [
          {'urls': 'stun:stun.l.google.com:19302'},
          {'urls': 'stun:stun1.l.google.com:19302'},
        ],
      });

      for (final track in _localStream!.getTracks()) {
        await _peerConnection!.addTrack(track, _localStream!);
      }

      _peerConnection!.onTrack = (event) {
        if (event.streams.isNotEmpty && mounted) {
          setState(() => _remoteRenderer.srcObject = event.streams.first);
        }
      };

      _peerConnection!.onIceCandidate = (candidate) async {
        if (_callId == null || candidate.candidate == null) return;
        try {
          await http.post(
            Uri.parse('${AuthNotifier.apiBaseUrl}/api/calls/signal'),
            headers: AuthNotifier.authHeaders(),
            body: jsonEncode({
              'call_id': _callId,
              'ice_candidate': candidate.toMap(),
            }),
          );
        } catch (_) {}
      };

      _peerConnection!.onConnectionState = (state) {
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected &&
            mounted) {
          _startDurationTimer();
          setState(() => _callStatus = 'connected');
        } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed &&
            mounted) {
          setState(() {
            _callStatus = 'failed';
            _errorNote =
                'Peer-to-peer connection could not traverse this network (no TURN relay on ₹0 tier).';
          });
        }
      };

      if (_isIncoming) {
        _callId = widget.incomingCall!['id']?.toString();
        setState(() => _callStatus = 'ringing');
      } else {
        await _startOutgoingCall();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _callStatus = 'failed';
          _errorNote = 'Unable to initialize call media: $e';
        });
      }
    }
  }

  Future<void> _startOutgoingCall() async {
    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);

    final res = await http
        .post(
          Uri.parse('${AuthNotifier.apiBaseUrl}/api/calls/initiate'),
          headers: AuthNotifier.authHeaders(),
          body: jsonEncode({
            'couple_id': widget.coupleId,
            'call_type': widget.callType,
            'offer_sdp': {'sdp': offer.sdp, 'type': offer.type},
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (res.statusCode == 201) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      _callId = data['call']?['id']?.toString();
      if (mounted) setState(() => _callStatus = 'ringing');
      _startSignalingPoll();
    } else {
      final err = jsonDecode(res.body)['error']?.toString() ?? 'Call failed.';
      if (mounted) {
        setState(() {
          _callStatus = 'failed';
          _errorNote = err;
        });
      }
    }
  }

  Future<void> _acceptIncomingCall() async {
    if (_callId == null || _peerConnection == null) return;
    try {
      final offerMap = widget.incomingCall?['offer_sdp'] as Map<String, dynamic>?;
      if (offerMap != null) {
        await _peerConnection!.setRemoteDescription(
          RTCSessionDescription(offerMap['sdp'], offerMap['type']),
        );
        _remoteDescSet = true;
      }
      final answer = await _peerConnection!.createAnswer();
      await _peerConnection!.setLocalDescription(answer);

      await http.post(
        Uri.parse('${AuthNotifier.apiBaseUrl}/api/calls/respond'),
        headers: AuthNotifier.authHeaders(),
        body: jsonEncode({
          'call_id': _callId,
          'action': 'accept',
          'answer_sdp': {'sdp': answer.sdp, 'type': answer.type},
        }),
      );
      _startDurationTimer();
      if (mounted) setState(() => _callStatus = 'connected');
      _startSignalingPoll();
    } catch (e) {
      if (mounted) {
        setState(() {
          _callStatus = 'failed';
          _errorNote = 'Failed to accept call: $e';
        });
      }
    }
  }

  Future<void> _rejectIncomingCall() async {
    if (_callId != null) {
      try {
        await http.post(
          Uri.parse('${AuthNotifier.apiBaseUrl}/api/calls/respond'),
          headers: AuthNotifier.authHeaders(),
          body: jsonEncode({'call_id': _callId, 'action': 'reject'}),
        );
      } catch (_) {}
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _startSignalingPoll() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_callId == null || !mounted) return;
      try {
        final res = await http.get(
          Uri.parse(
            '${AuthNotifier.apiBaseUrl}/api/calls/active?couple_id=${Uri.encodeComponent(widget.coupleId)}',
          ),
          headers: AuthNotifier.authHeaders(),
        );
        if (res.statusCode != 200) return;
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final call = data['call'] as Map<String, dynamic>?;
        if (call == null || call['id'] != _callId) {
          if (mounted && _callStatus != 'ended') {
            setState(() => _callStatus = 'ended');
            Future.delayed(const Duration(milliseconds: 600), () {
              if (mounted) Navigator.of(context).pop();
            });
          }
          return;
        }

        if (!_isIncoming && !_remoteDescSet && call['answer_sdp'] is Map) {
          final ans = call['answer_sdp'] as Map<String, dynamic>;
          await _peerConnection?.setRemoteDescription(
            RTCSessionDescription(ans['sdp'], ans['type']),
          );
          _remoteDescSet = true;
          _startDurationTimer();
          if (mounted) setState(() => _callStatus = 'connected');
        }

        final iceList = (_isIncoming
                ? call['ice_caller']
                : call['ice_callee']) as List<dynamic>? ??
            [];
        while (_appliedIceCount < iceList.length) {
          final c = iceList[_appliedIceCount] as Map<String, dynamic>;
          await _peerConnection?.addCandidate(
            RTCIceCandidate(c['candidate'], c['sdpMid'], c['sdpMLineIndex']),
          );
          _appliedIceCount++;
        }
      } catch (_) {}
    });
  }

  void _startDurationTimer() {
    if (_durationTimer != null) return;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds++);
    });
  }

  Future<void> _endCall({String reason = 'ended'}) async {
    if (_ending) return;
    _ending = true;
    _pollTimer?.cancel();
    _durationTimer?.cancel();
    if (_callId != null) {
      try {
        await http.post(
          Uri.parse('${AuthNotifier.apiBaseUrl}/api/calls/end'),
          headers: AuthNotifier.authHeaders(),
          body: jsonEncode({'call_id': _callId, 'reason': reason}),
        );
      } catch (_) {}
    }
    await _cleanupMedia();
    if (mounted) Navigator.of(context).pop();
  }

  void _toggleMic() {
    setState(() => _micMuted = !_micMuted);
    _localStream?.getAudioTracks().forEach((t) => t.enabled = !_micMuted);
  }

  void _toggleCamera() {
    if (!_isVideo) return;
    setState(() => _cameraEnabled = !_cameraEnabled);
    _localStream?.getVideoTracks().forEach((t) => t.enabled = _cameraEnabled);
  }

  Future<void> _switchCamera() async {
    if (!_isVideo) return;
    final tracks = _localStream?.getVideoTracks() ?? [];
    if (tracks.isNotEmpty) {
      await Helper.switchCamera(tracks.first);
      if (mounted) setState(() => _isFrontCamera = !_isFrontCamera);
    }
  }

  Future<void> _toggleSpeaker() async {
    setState(() => _speakerOn = !_speakerOn);
    await Helper.setSpeakerphoneOn(_speakerOn);
  }

  String _formatDuration(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final statusLabel = switch (_callStatus) {
      'connecting' => 'Connecting...',
      'ringing' => _isIncoming ? 'Incoming ${widget.callType} call...' : 'Ringing...',
      'connected' => _formatDuration(_elapsedSeconds),
      'failed' => 'Call failed',
      _ => 'Call ended',
    };

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_isVideo && _callStatus == 'connected')
            RTCVideoView(_remoteRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
          else
            Container(
              decoration: const BoxDecoration(gradient: AppColors.splashGradient),
            ),

          if (_isVideo && _cameraEnabled)
            Positioned(
              top: 56,
              right: 16,
              width: 112,
              height: 156,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: RTCVideoView(
                  _localRenderer,
                  mirror: _isFrontCamera,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            ),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Column(
                children: [
                  const SizedBox(height: 24),
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: AppColors.primaryLight.withValues(alpha: 0.2),
                    child: Text(
                      widget.partnerName.isNotEmpty
                          ? widget.partnerName[0].toUpperCase()
                          : 'P',
                      style: AppTypography.displayMedium.copyWith(
                        color: AppColors.primaryLight,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.partnerName,
                    style: AppTypography.headlineLarge.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    statusLabel,
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.darkTextSecondary,
                    ),
                  ),
                  if (_errorNote != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _errorNote!,
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.errorDark,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (_isIncoming && _callStatus == 'ringing')
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CallActionCircle(
                          icon: Icons.call_end_rounded,
                          label: 'Decline',
                          color: AppColors.error,
                          onTap: _rejectIncomingCall,
                        ),
                        _CallActionCircle(
                          icon: _isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                          label: 'Accept',
                          color: AppColors.success,
                          onTap: _acceptIncomingCall,
                        ),
                      ],
                    )
                  else
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 18,
                      runSpacing: 14,
                      children: [
                        _CallActionCircle(
                          icon: _micMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          label: _micMuted ? 'Unmute' : 'Mute',
                          color: _micMuted
                              ? AppColors.primaryLight
                              : AppColors.darkSurfaceHigh,
                          onTap: _toggleMic,
                        ),
                        _CallActionCircle(
                          icon: _speakerOn
                              ? Icons.volume_up_rounded
                              : Icons.hearing_rounded,
                          label: 'Speaker',
                          color: _speakerOn
                              ? AppColors.primaryLight
                              : AppColors.darkSurfaceHigh,
                          onTap: _toggleSpeaker,
                        ),
                        if (_isVideo) ...[
                          _CallActionCircle(
                            icon: _cameraEnabled
                                ? Icons.videocam_rounded
                                : Icons.videocam_off_rounded,
                            label: 'Camera',
                            color: AppColors.darkSurfaceHigh,
                            onTap: _toggleCamera,
                          ),
                          _CallActionCircle(
                            icon: Icons.cameraswitch_rounded,
                            label: 'Flip',
                            color: AppColors.darkSurfaceHigh,
                            onTap: _switchCamera,
                          ),
                        ],
                        _CallActionCircle(
                          icon: Icons.call_end_rounded,
                          label: 'End',
                          color: AppColors.error,
                          onTap: () => _endCall(
                            reason: _callStatus == 'failed' ? 'failed' : 'ended',
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CallActionCircle extends StatelessWidget {
  const _CallActionCircle({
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: AppTypography.caption.copyWith(color: Colors.white),
        ),
      ],
    );
  }
}

/// Real Call History Bottom Sheet (backed by GET /api/calls/history, zero dummy data).
Future<void> showCallHistorySheet(
  BuildContext context, {
  required String coupleId,
  required String currentUserId,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.ssSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => FutureBuilder<http.Response>(
      future: http
          .get(
            Uri.parse(
              '${AuthNotifier.apiBaseUrl}/api/calls/history?couple_id=${Uri.encodeComponent(coupleId)}',
            ),
            headers: AuthNotifier.authHeaders(),
          )
          .timeout(const Duration(seconds: 20)),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 260,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        List<Map<String, dynamic>> calls = [];
        if (snap.hasData && snap.data!.statusCode == 200) {
          final body = jsonDecode(snap.data!.body) as Map<String, dynamic>;
          calls = (body['calls'] as List<dynamic>? ?? [])
              .cast<Map<String, dynamic>>();
        }
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Call History',
                style: AppTypography.headlineSmall
                    .copyWith(color: ctx.ssTextPrimary),
              ),
              const SizedBox(height: 12),
              if (calls.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'No calls recorded yet.',
                      style: AppTypography.bodyMedium
                          .copyWith(color: ctx.ssTextSecondary),
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: calls.length,
                    separatorBuilder: (_, __) => Divider(color: ctx.ssBorder),
                    itemBuilder: (_, i) {
                      final c = calls[i];
                      final isOutgoing = c['caller_id'] == currentUserId;
                      final status = c['status']?.toString() ?? 'ended';
                      final isVideo = c['call_type'] == 'video';
                      final dur = (c['duration_seconds'] as num?)?.toInt() ?? 0;
                      final dt = DateTime.tryParse(
                        c['started_at']?.toString() ?? '',
                      )?.toLocal();
                      final timeStr = dt != null
                          ? DateFormat('MMM d, h:mm a').format(dt)
                          : '';
                      return ListTile(
                        leading: Icon(
                          isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                          color: status == 'missed' || status == 'failed'
                              ? AppColors.error
                              : ctx.ssPrimary,
                        ),
                        title: Text(
                          '${isOutgoing ? 'Outgoing' : 'Incoming'} ${isVideo ? 'Video' : 'Voice'} • ${status.toUpperCase()}',
                          style: AppTypography.titleMedium
                              .copyWith(color: ctx.ssTextPrimary),
                        ),
                        subtitle: Text(
                          '$timeStr${dur > 0 ? ' • ${dur}s' : ''}',
                          style: AppTypography.caption
                              .copyWith(color: ctx.ssTextSecondary),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
