import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';

class LoveEffectSpec {
  final String id;
  final String name;
  final String emoji;
  final String secondaryEmoji;
  final Color accentColor;
  final String subtitle;
  final bool riseUp;

  const LoveEffectSpec({
    required this.id,
    required this.name,
    required this.emoji,
    required this.secondaryEmoji,
    required this.accentColor,
    required this.subtitle,
    this.riseUp = false,
  });
}

const List<LoveEffectSpec> kLoveEffectsCatalog = [
  LoveEffectSpec(id: 'rose_rain', name: 'Rose Rain', emoji: '🌹', secondaryEmoji: '🌸', accentColor: Color(0xFFE91E63), subtitle: 'Red & pink roses falling across the screen'),
  LoveEffectSpec(id: 'teddy_hug', name: 'Teddy Hug', emoji: '🧸', secondaryEmoji: '💖', accentColor: Color(0xFFFF8A65), subtitle: 'Warm virtual teddy bear hug'),
  LoveEffectSpec(id: 'heart_rain', name: 'Heart Rain', emoji: '💖', secondaryEmoji: '💗', accentColor: Color(0xFFFF4D8D), subtitle: 'Glowing hearts floating across the screen'),
  LoveEffectSpec(id: 'flying_kiss', name: 'Flying Kiss', emoji: '💋', secondaryEmoji: '💕', accentColor: Color(0xFFF06292), subtitle: 'Romantic kiss with floating hearts'),
  LoveEffectSpec(id: 'love_letter', name: 'Love Letter', emoji: '💌', secondaryEmoji: '💓', accentColor: Color(0xFFEC407A), subtitle: 'Envelope opens & releases hearts'),
  LoveEffectSpec(id: 'butterfly_love', name: 'Butterfly Love', emoji: '🦋', secondaryEmoji: '✨', accentColor: Color(0xFFAB47BC), subtitle: 'Colorful butterflies flutter around'),
  LoveEffectSpec(id: 'chocolate_love', name: 'Chocolate Love', emoji: '🍫', secondaryEmoji: '🤎', accentColor: Color(0xFF8D6E63), subtitle: 'Sweet chocolates with romantic sparkles'),
  LoveEffectSpec(id: 'forever_together', name: 'Forever Together', emoji: '💞', secondaryEmoji: '✨', accentColor: Color(0xFFFF4081), subtitle: 'Two glowing hearts join with sparkles'),
  LoveEffectSpec(id: 'miss_you', name: 'Miss You', emoji: '🥺', secondaryEmoji: '💜', accentColor: Color(0xFF7E57C2), subtitle: 'Soft emotional floating hearts'),
  LoveEffectSpec(id: 'romantic_fireworks', name: 'Romantic Fireworks', emoji: '🎆', secondaryEmoji: '💖', accentColor: Color(0xFFFFCA28), subtitle: 'Heart-shaped fireworks burst across chat'),
  LoveEffectSpec(id: 'starry_love', name: 'Starry Love', emoji: '✨', secondaryEmoji: '🌟', accentColor: Color(0xFFFFD54F), subtitle: 'Twinkling stars & glowing particles'),
  LoveEffectSpec(id: 'flower_bouquet', name: 'Flower Bouquet', emoji: '💐', secondaryEmoji: '🌷', accentColor: Color(0xFF66BB6A), subtitle: 'Blooming animated flower bouquet'),
  LoveEffectSpec(id: 'virtual_hug', name: 'Virtual Hug', emoji: '🫂', secondaryEmoji: '🤍', accentColor: Color(0xFF42A5F5), subtitle: 'Two hearts embrace warmly'),
  LoveEffectSpec(id: 'gift_surprise', name: 'Gift Surprise', emoji: '🎁', secondaryEmoji: '🎉', accentColor: Color(0xFFFF7043), subtitle: 'Gift box opens with hearts & confetti'),
  LoveEffectSpec(id: 'love_balloon', name: 'Love Balloon', emoji: '🎈', secondaryEmoji: '❤️', accentColor: Color(0xFFEF5350), subtitle: 'Heart balloons float upward', riseUp: true),
  LoveEffectSpec(id: 'moonlit_kiss', name: 'Moonlit Spark', emoji: '🌙', secondaryEmoji: '💫', accentColor: Color(0xFF5C6BC0), subtitle: 'Soft moonlit glow & stardust', riseUp: true),
  LoveEffectSpec(id: 'eternal_ring', name: 'Promise Spark', emoji: '💍', secondaryEmoji: '💎', accentColor: Color(0xFF26C6DA), subtitle: 'Shimmering ring & heart halo'),
  LoveEffectSpec(id: 'cupid_arrow', name: 'Cupid Arrow', emoji: '💘', secondaryEmoji: '✨', accentColor: Color(0xFFE53935), subtitle: 'Cupid arrow & glowing heart burst'),
];

LoveEffectSpec? findLoveEffect(String? effectId) {
  if (effectId == null || effectId.isEmpty) return null;
  for (final e in kLoveEffectsCatalog) {
    if (e.id == effectId) return e;
  }
  return null;
}

/// Non-blocking animated overlay for Chat Love Effects with Dismiss & reduced-motion support.
class LoveEffectsOverlay extends StatefulWidget {
  final LoveEffectSpec effect;
  final String? messageText;
  final VoidCallback onFinished;

  const LoveEffectsOverlay({
    super.key,
    required this.effect,
    this.messageText,
    required this.onFinished,
  });

  @override
  State<LoveEffectsOverlay> createState() => _LoveEffectsOverlayState();
}

class _LoveEffectsOverlayState extends State<LoveEffectsOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          widget.onFinished();
        }
      });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final size = MediaQuery.sizeOf(context);
    final e = widget.effect;

    return Stack(
      children: [
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final t = reducedMotion ? 0.5 : _ctrl.value;
              final fade = t < 0.15
                  ? (t / 0.15)
                  : (t > 0.8 ? ((1.0 - t) / 0.2).clamp(0.0, 1.0) : 1.0);
              return Opacity(
                opacity: fade,
                child: Stack(
                  children: [
                    if (!reducedMotion)
                      ...List.generate(18, (i) {
                        final laneX = ((i * 67 + 23) % 92) / 100.0 * size.width;
                        final speed = 0.75 + (i % 4) * 0.18;
                        final progress = (t * speed + (i % 5) * 0.08).clamp(0.0, 1.0);
                        final y = e.riseUp
                            ? size.height * (0.9 - progress * 0.85)
                            : size.height * (0.05 + progress * 0.85);
                        final sway = math.sin(progress * math.pi * 3 + i) * 18;
                        return Positioned(
                          left: (laneX + sway).clamp(8.0, size.width - 42),
                          top: y,
                          child: Text(
                            i.isEven ? e.emoji : e.secondaryEmoji,
                            style: TextStyle(fontSize: 22 + (i % 3) * 6.0),
                          ),
                        );
                      }),
                    Center(
                      child: Transform.scale(
                        scale: reducedMotion ? 1.0 : (0.85 + math.sin(t * math.pi) * 0.28),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: e.accentColor.withValues(alpha: 0.7), width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: e.accentColor.withValues(alpha: 0.35),
                                blurRadius: 24,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(e.emoji, style: const TextStyle(fontSize: 48)),
                              const SizedBox(height: 6),
                              Text(
                                e.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              if (widget.messageText != null &&
                                  widget.messageText!.trim().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 220),
                                  child: Text(
                                    widget.messageText!,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Positioned(
          top: 12,
          right: 14,
          child: Material(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: widget.onFinished,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.close_rounded, color: Colors.white, size: 15),
                    SizedBox(width: 4),
                    Text('Dismiss', style: TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class LoveEffectsPickerSheet extends StatefulWidget {
  final void Function(LoveEffectSpec effect, String message) onSend;

  const LoveEffectsPickerSheet({super.key, required this.onSend});

  @override
  State<LoveEffectsPickerSheet> createState() => _LoveEffectsPickerSheetState();
}

class _LoveEffectsPickerSheetState extends State<LoveEffectsPickerSheet> {
  LoveEffectSpec _selected = kLoveEffectsCatalog.first;
  LoveEffectSpec? _previewing;
  final TextEditingController _msgCtrl = TextEditingController();

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome_rounded, color: AppColors.primaryLight),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Love Effects',
                        style: AppTypography.headlineSmall.copyWith(color: context.ssTextPrimary),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
                Text(
                  'Tap an effect to select, preview it, or attach a romantic note.',
                  style: AppTypography.bodySmall.copyWith(color: context.ssTextSecondary),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 250,
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      childAspectRatio: 1.08,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: kLoveEffectsCatalog.length,
                    itemBuilder: (ctx, idx) {
                      final eff = kLoveEffectsCatalog[idx];
                      final isSel = eff.id == _selected.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _selected = eff),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isSel
                                ? eff.accentColor.withValues(alpha: 0.16)
                                : context.ssSurfaceHigh,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSel ? eff.accentColor : context.ssBorder,
                              width: isSel ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(eff.emoji, style: const TextStyle(fontSize: 26)),
                              const SizedBox(height: 4),
                              Text(
                                eff.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                                  color: context.ssTextPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _msgCtrl,
                  maxLines: 1,
                  style: TextStyle(color: context.ssTextPrimary),
                  decoration: InputDecoration(
                    hintText: 'Optional message with ${_selected.name}...',
                    filled: true,
                    fillColor: context.ssSurfaceHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () => setState(() => _previewing = _selected),
                        icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Preview', maxLines: 1, softWrap: false),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 4,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _selected.accentColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          final note = _msgCtrl.text.trim();
                          Navigator.pop(context);
                          widget.onSend(_selected, note);
                        },
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: Text('Send ${_selected.emoji}'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_previewing != null)
            Positioned.fill(
              child: LoveEffectsOverlay(
                effect: _previewing!,
                messageText: _msgCtrl.text.trim(),
                onFinished: () {
                  if (mounted) setState(() => _previewing = null);
                },
              ),
            ),
        ],
      ),
    );
  }
}
