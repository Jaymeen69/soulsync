import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';

/// Full-screen romantic celebration shown once per newly paired couple on both devices.
class PartnerConnectedAnimationDialog extends StatefulWidget {
  final String userName;
  final String? userAvatarUrl;
  final String partnerName;
  final String? partnerAvatarUrl;

  const PartnerConnectedAnimationDialog({
    super.key,
    required this.userName,
    this.userAvatarUrl,
    required this.partnerName,
    this.partnerAvatarUrl,
  });

  static Future<void> show(
    BuildContext context, {
    required String userName,
    String? userAvatarUrl,
    required String partnerName,
    String? partnerAvatarUrl,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Partner Connected',
      barrierColor: Colors.black.withValues(alpha: 0.85),
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (ctx, _, __) => PartnerConnectedAnimationDialog(
        userName: userName,
        userAvatarUrl: userAvatarUrl,
        partnerName: partnerName,
        partnerAvatarUrl: partnerAvatarUrl,
      ),
    );
  }

  @override
  State<PartnerConnectedAnimationDialog> createState() =>
      _PartnerConnectedAnimationDialogState();
}

class _PartnerConnectedAnimationDialogState
    extends State<PartnerConnectedAnimationDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _firedJoinHaptic = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    );
    HapticFeedback.mediumImpact();
    _ctrl.addListener(() {
      if (!_firedJoinHaptic && _ctrl.value >= 0.45) {
        _firedJoinHaptic = true;
        HapticFeedback.heavyImpact();
      }
    });
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _dismiss();
      }
    });
    _ctrl.forward();
  }

  void _dismiss() {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _avatar(String name, String? url) {
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '❤';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.primaryGradient,
            border: Border.all(color: Colors.white70, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.45),
                blurRadius: 16,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: url != null && url.isNotEmpty
              ? Image.network(
                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Center(
                    child: Text(initial,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold)),
                  ),
                )
              : Center(
                  child: Text(initial,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold)),
                ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 110,
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Stack(
          children: [
            // Soft radial romantic glow + particles
            AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                final t = reducedMotion ? 1.0 : _ctrl.value;
                final joinProgress = Curves.easeInOutCubic.transform(
                  (t / 0.48).clamp(0.0, 1.0),
                );
                final glowOpacity = ((t - 0.35) / 0.35).clamp(0.0, 1.0);
                final dx = 72.0 * (1.0 - joinProgress);

                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: 150,
                          width: 260,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (!reducedMotion)
                                ...List.generate(10, (i) {
                                  final angle = (i / 10) * math.pi * 2;
                                  final dist = 28.0 + 70.0 * glowOpacity;
                                  return Transform.translate(
                                    offset: Offset(
                                      math.cos(angle) * dist,
                                      math.sin(angle) * dist - 14 * glowOpacity,
                                    ),
                                    child: Opacity(
                                      opacity: (1.0 - (t - 0.65).clamp(0.0, 1.0)) *
                                          glowOpacity,
                                      child: Icon(
                                        Icons.favorite,
                                        color: i.isEven
                                            ? AppColors.primaryLight
                                            : const Color(0xFFFFD166),
                                        size: 14 + (i % 3) * 4.0,
                                      ),
                                    ),
                                  );
                                }),
                              // Radial aura
                              Container(
                                width: 92 + 34 * glowOpacity,
                                height: 92 + 34 * glowOpacity,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.35 + 0.35 * glowOpacity),
                                      blurRadius: 36,
                                      spreadRadius: 8 * glowOpacity,
                                    ),
                                  ],
                                ),
                              ),
                              // Left & right glowing hearts moving together
                              Transform.translate(
                                offset: Offset(-dx, 0),
                                child: const Icon(Icons.favorite_rounded,
                                    color: AppColors.primaryLight, size: 54),
                              ),
                              Transform.translate(
                                offset: Offset(dx, 0),
                                child: const Icon(Icons.favorite_rounded,
                                    color: Color(0xFFFF4D8D), size: 54),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _avatar(widget.userName, widget.userAvatarUrl),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 22, left: 8, right: 8),
                              child: Icon(Icons.link_rounded,
                                  color: Colors.white.withValues(alpha: 0.85), size: 22),
                            ),
                            _avatar(widget.partnerName, widget.partnerAvatarUrl),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Two Hearts, One Connection.',
                          textAlign: TextAlign.center,
                          style: AppTypography.displayMedium.copyWith(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'You and ${widget.partnerName} are now connected privately.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 14, height: 1.4),
                        ),
                        const SizedBox(height: 28),
                        TextButton.icon(
                          onPressed: _dismiss,
                          icon: const Icon(Icons.arrow_forward_rounded,
                              color: Colors.white70, size: 18),
                          label: const Text('Go to Dashboard',
                              style: TextStyle(color: Colors.white70, fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            Positioned(
              top: 12,
              right: 16,
              child: TextButton(
                onPressed: _dismiss,
                child: const Text('Skip',
                    style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
