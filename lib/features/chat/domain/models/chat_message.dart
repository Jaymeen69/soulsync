class ChatMessage {
  final String id;
  final String? clientMsgId;
  final String coupleId;
  final String senderId;
  final String senderName;
  final String content;
  final String mediaType; // 'text', 'image', 'voice', 'gift', 'love_effect'
  final String? mediaUrl;
  final String? effectId;
  final String? voiceDuration;
  final String? replyToId;
  final String? replyPreview;
  final Map<String, List<String>> reactions;
  final bool isRead;
  final bool delivered;
  final bool isSending;
  final bool isFailed;
  final bool deletedForEveryone;
  final DateTime? editedAt;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    this.clientMsgId,
    required this.coupleId,
    required this.senderId,
    required this.senderName,
    required this.content,
    this.mediaType = 'text',
    this.mediaUrl,
    this.effectId,
    this.voiceDuration,
    this.replyToId,
    this.replyPreview,
    this.reactions = const {},
    this.isRead = false,
    this.delivered = true,
    this.isSending = false,
    this.isFailed = false,
    this.deletedForEveryone = false,
    this.editedAt,
    required this.createdAt,
  });

  ChatMessage copyWith({
    String? id,
    String? content,
    bool? isRead,
    bool? delivered,
    bool? isSending,
    bool? isFailed,
    bool? deletedForEveryone,
    DateTime? editedAt,
    Map<String, List<String>>? reactions,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      clientMsgId: clientMsgId,
      coupleId: coupleId,
      senderId: senderId,
      senderName: senderName,
      content: content ?? this.content,
      mediaType: mediaType,
      mediaUrl: mediaUrl,
      effectId: effectId,
      voiceDuration: voiceDuration,
      replyToId: replyToId,
      replyPreview: replyPreview,
      reactions: reactions ?? this.reactions,
      isRead: isRead ?? this.isRead,
      delivered: delivered ?? this.delivered,
      isSending: isSending ?? this.isSending,
      isFailed: isFailed ?? this.isFailed,
      deletedForEveryone: deletedForEveryone ?? this.deletedForEveryone,
      editedAt: editedAt ?? this.editedAt,
      createdAt: createdAt,
    );
  }

  /// Resolves relative `/api/chat/media/...` URLs with auth token for image/audio players.
  String? resolvedMediaUrl(String baseUrl, String? token) {
    final raw = mediaUrl;
    if (raw == null || raw.isEmpty) return null;
    final full = raw.startsWith('http') ? raw : '$baseUrl$raw';
    if (token == null || token.isEmpty || !raw.startsWith('/api/chat/media/')) {
      return full;
    }
    final sep = full.contains('?') ? '&' : '?';
    return '$full${sep}token=${Uri.encodeQueryComponent(token)}';
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final Map<String, List<String>> parsedReactions = {};
    if (json['reactions'] is Map) {
      (json['reactions'] as Map).forEach((k, v) {
        if (v is List) {
          parsedReactions[k.toString()] = v.map((e) => e.toString()).toList();
        }
      });
    }

    return ChatMessage(
      id: json['id']?.toString() ?? '',
      clientMsgId: json['client_msg_id']?.toString(),
      coupleId: json['couple_id']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      senderName: json['sender_name']?.toString() ?? 'Partner',
      content: json['content']?.toString() ?? '',
      mediaType: json['media_type']?.toString() ?? 'text',
      mediaUrl: json['media_url']?.toString(),
      effectId: json['effect_id']?.toString(),
      voiceDuration: json['voice_duration']?.toString(),
      replyToId: json['reply_to_id']?.toString(),
      replyPreview: json['reply_preview']?.toString(),
      reactions: parsedReactions,
      isRead: json['is_read'] == true,
      delivered: json['delivered'] == true,
      isSending: json['is_sending'] == true,
      isFailed: json['is_failed'] == true,
      deletedForEveryone: json['deleted_for_everyone'] == true,
      editedAt: json['edited_at'] != null
          ? DateTime.tryParse(json['edited_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'client_msg_id': clientMsgId,
        'couple_id': coupleId,
        'sender_id': senderId,
        'sender_name': senderName,
        'content': content,
        'media_type': mediaType,
        'media_url': mediaUrl,
        'effect_id': effectId,
        'voice_duration': voiceDuration,
        'reply_to_id': replyToId,
        'reply_preview': replyPreview,
        'reactions': reactions,
        'is_read': isRead,
        'delivered': delivered,
        'is_sending': isSending,
        'is_failed': isFailed,
        'deleted_for_everyone': deletedForEveryone,
        'edited_at': editedAt?.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
      };
}
