import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/history_item.dart';
import '../services/history_services.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final ImagePicker _picker = ImagePicker();

  bool _handled = false;
  bool _torchOn = false;
  DateTime _lastWarning = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  void _warnUnreadable() {
    final now = DateTime.now();
    if (now.difference(_lastWarning).inSeconds < 3) return;
    _lastWarning = now;
    _showMessage('Could not read this QR code. Try again.');
  }

  // Camera detection
  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handled) return;
    if (capture.barcodes.isEmpty) return;

    final value = capture.barcodes.first.rawValue;
    if (value == null || value.trim().isEmpty) {
      _warnUnreadable();
      return;
    }

    _handled = true;
    await _showResult(value);
  }

  // Choose a photo from the gallery and scan it
  Future<void> _scanFromGallery() async {
    if (_handled) return;
    _handled = true; // stop the camera from detecting while we pick

    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null) {
        _handled = false; // user cancelled
        return;
      }

      final capture = await _controller.analyzeImage(picked.path);
      final value = (capture != null && capture.barcodes.isNotEmpty)
          ? capture.barcodes.first.rawValue
          : null;

      if (value == null || value.trim().isEmpty) {
        _showMessage('No QR code found in this image');
        _handled = false;
        return;
      }

      await _showResult(value);
    } catch (e) {
      _showMessage('Could not read the image: $e');
      _handled = false;
    }
  }

  // Shows the result popup (used by camera and gallery)
  Future<void> _showResult(String value) async {
    await HistoryService.add(HistoryItem(
      data: value,
      source: 'scanned',
      time: DateTime.now(),
    ));
    await _controller.stop();
    if (!mounted) return;

    final uri = Uri.tryParse(value);
    final isLink = uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'tel');

    await showModalBottomSheet(
      context: context,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Scanned result',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SelectableText(value),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: value));
                      if (sheetContext.mounted) {
                        ScaffoldMessenger.of(sheetContext).showSnackBar(
                          const SnackBar(content: Text('Copied')),
                        );
                      }
                    },
                  ),
                ),
                if (isLink) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Open'),
                      onPressed: () async {
                        final ok = await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                        if (!ok && sheetContext.mounted) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                            const SnackBar(
                                content: Text('Could not open this link')),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: const Text('Scan again'),
              ),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    _handled = false;
    await _controller.start();
  }

  Widget _buildError(MobileScannerException error) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography, color: Colors.white, size: 64),
            const SizedBox(height: 16),
            Text(
              denied
                  ? 'Camera permission is denied.\nGo to Settings > Apps > QR App > Permissions > Camera and allow it.'
                  : 'The camera could not start.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _controller.start(),
              child: const Text('Try again'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _scanFromGallery,
              child: const Text('Scan from gallery instead'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan QR'),
        actions: [
          IconButton(
            icon: const Icon(Icons.photo_library),
            tooltip: 'Scan from gallery',
            onPressed: _scanFromGallery,
          ),
          IconButton(
            icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off),
            tooltip: 'Flashlight',
            onPressed: () async {
              await _controller.toggleTorch();
              setState(() => _torchOn = !_torchOn);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => _buildError(error),
          ),
          Center(
            child: IgnorePointer(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 32),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Place the QR code inside the frame',
                  style: TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}