import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Displays the authenticated user's invitation QR code (contains ONLY the invite code, no secrets).
Future<void> showMyQrCodeSheet(BuildContext context, WidgetRef ref) async {
  bool isRefreshing = false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.ssSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Consumer(
      builder: (ctx, cRef, _) {
        final user = cRef.watch(currentUserProvider);
        final inviteCode = user?.inviteCode ?? '';
        final qrPayload = inviteCode.isNotEmpty ? 'soulsync://pair?code=$inviteCode' : '';

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: ctx.ssBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (user?.isConnectedToPartner == true) ...[
                      Icon(Icons.favorite_rounded, color: ctx.ssPrimary, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        'Connected with ${user?.partnerName ?? 'Partner'}',
                        style: AppTypography.headlineSmall.copyWith(color: ctx.ssTextPrimary),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your private couple space is already active. Pairing QR codes are hidden while connected.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: ctx.ssTextSecondary, fontSize: 13, height: 1.4),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.dashboard_rounded),
                          label: const Text('Go to Couple Dashboard'),
                        ),
                      ),
                    ] else ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'My Partner QR Code',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: ctx.ssTextPrimary,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: Icon(Icons.close_rounded, color: ctx.ssTextSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ask your partner to open SoulSync → Quick Connection → Scan QR Code to pair instantly.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: ctx.ssTextSecondary),
                    ),
                    const SizedBox(height: 18),
                    if (qrPayload.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          'Invitation code unavailable. Please tap Refresh Code below.',
                          style: TextStyle(color: ctx.ssTextSecondary, fontSize: 13),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.2), width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.12),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: QrImageView(
                          data: qrPayload,
                          version: QrVersions.auto,
                          size: 200,
                          backgroundColor: Colors.white,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Color(0xFF2D144D),
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Color(0xFF1A1033),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    if (inviteCode.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: ctx.ssSurfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: ctx.ssBorder),
                        ),
                        child: Text(
                          inviteCode,
                          style: AppTypography.headlineSmall.copyWith(
                            letterSpacing: 3,
                            color: ctx.ssPrimary,
                          ),
                        ),
                      ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: inviteCode.isEmpty
                                ? null
                                : () {
                                    Clipboard.setData(ClipboardData(text: inviteCode));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Copied code $inviteCode to clipboard.')),
                                    );
                                  },
                            icon: const Icon(Icons.copy_rounded, size: 17),
                            label: const Text('Copy Code'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: inviteCode.isEmpty
                                ? null
                                : () {
                                    Share.share(
                                      'Join me on SoulSync! Use my partner invitation code: $inviteCode (or scan my QR code in Quick Connection).',
                                      subject: 'SoulSync Partner Invitation',
                                    );
                                  },
                            icon: const Icon(Icons.share_rounded, size: 17),
                            label: const Text('Share'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: isRefreshing
                          ? null
                          : () async {
                              setSheetState(() => isRefreshing = true);
                              try {
                                final newCode = await cRef.read(authProvider.notifier).refreshInviteCode();
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('New QR code generated ($newCode). Previous QR is now invalid.')),
                                  );
                                }
                              } catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
                                  );
                                }
                              } finally {
                                if (ctx.mounted) setSheetState(() => isRefreshing = false);
                              }
                            },
                      icon: isRefreshing
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(isRefreshing ? 'Refreshing...' : 'Refresh QR Code (Invalidates Old)'),
                    ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

/// Full-screen QR scanner that validates and connects eligible partners atomically.
class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({super.key});

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    autoStart: true,
    detectionSpeed: DetectionSpeed.normal,
  );
  bool _hasPermission = false;
  bool _checkingPermission = true;
  bool _isConnecting = false;
  bool _torchOn = false;
  String? _errorMsg;
  String? _lastScannedCode;
  DateTime? _lastScanAt;

  @override
  void initState() {
    super.initState();
    _checkCameraPermission();
  }

  Future<void> _checkCameraPermission() async {
    setState(() {
      _checkingPermission = true;
      _errorMsg = null;
    });
    final status = await Permission.camera.request();
    if (!mounted) return;
    setState(() {
      _hasPermission = status.isGranted;
      _checkingPermission = false;
      if (!status.isGranted) {
        _errorMsg = status.isPermanentlyDenied
            ? 'Camera permission is permanently denied. Please enable Camera access in App Settings.'
            : 'Camera permission is required to scan your partner\'s QR code.';
      }
    });
    if (status.isGranted) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !_hasPermission) return;
        try {
          await _controller.start();
        } catch (_) {}
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isConnecting) return;
    final raw = capture.barcodes.firstOrNull?.rawValue?.trim();
    if (raw == null || raw.isEmpty) return;

    final now = DateTime.now();
    if (_lastScannedCode == raw &&
        _lastScanAt != null &&
        now.difference(_lastScanAt!).inMilliseconds < 2500) {
      return;
    }
    _lastScannedCode = raw;
    _lastScanAt = now;

    if (!raw.toLowerCase().startsWith('soulsync://pair') && !raw.toUpperCase().startsWith('SOUL-')) {
      setState(() => _errorMsg = 'Not a valid SoulSync partner QR code.');
      return;
    }

    setState(() {
      _isConnecting = true;
      _errorMsg = null;
    });

    try {
      await _controller.stop();
    } catch (_) {}

    try {
      final result = await ref.read(authProvider.notifier).connectByQr(raw);
      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      try {
        await _controller.start();
      } catch (_) {}
      setState(() {
        _isConnecting = false;
        _errorMsg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeUser = ref.watch(currentUserProvider);
    if (activeUser?.isConnectedToPartner == true) {
      return Scaffold(
        backgroundColor: context.ssBg,
        appBar: AppBar(
          title: const Text('Partner Connected'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.favorite_rounded, color: context.ssPrimary, size: 60),
                const SizedBox(height: 14),
                Text(
                  'Connected with ${activeUser?.partnerName ?? 'Partner'}',
                  style: AppTypography.headlineSmall.copyWith(color: context.ssTextPrimary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Your private couple space is already active. QR scanning is disabled while connected.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.ssTextSecondary, fontSize: 13.5, height: 1.45),
                ),
                const SizedBox(height: 22),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.dashboard_rounded),
                  label: const Text('Go to Couple Dashboard'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Scan Partner QR Code',
          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_hasPermission)
            IconButton(
              onPressed: () async {
                await _controller.toggleTorch();
                if (mounted) setState(() => _torchOn = !_torchOn);
              },
              icon: Icon(
                _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                color: _torchOn ? Colors.amber : Colors.white,
              ),
              tooltip: 'Toggle Flashlight',
            ),
        ],
      ),
      body: _checkingPermission
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : !_hasPermission
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.camera_alt_outlined, color: Colors.white70, size: 56),
                        const SizedBox(height: 16),
                        Text(
                          _errorMsg ?? 'Camera access is needed to scan QR codes.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: _checkCameraPermission,
                          child: const Text('Grant Camera Permission'),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: openAppSettings,
                          child: const Text('Open App Settings', style: TextStyle(color: Colors.white70)),
                        ),
                      ],
                    ),
                  ),
                )
              : Stack(
                  children: [
                    MobileScanner(
                      controller: _controller,
                      onDetect: _onDetect,
                      errorBuilder: (ctx, err, _) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Camera unavailable (${err.errorCode.name}). You can still connect using the partner invitation code.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    // Clear centered scan frame
                    Center(
                      child: Container(
                        width: 240,
                        height: 240,
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.primaryLight, width: 3),
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 36,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isConnecting) ...[
                              const CircularProgressIndicator(color: Colors.white),
                              const SizedBox(height: 10),
                              const Text(
                                'Verifying & connecting with partner...',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                              ),
                            ] else ...[
                              const Text(
                                'Scanning a valid partner QR code will pair your accounts immediately.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                              if (_errorMsg != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  _errorMsg!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
