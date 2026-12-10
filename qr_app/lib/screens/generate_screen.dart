import '../models/history_item.dart';
import '../services/history_services.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:gal/gal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

enum QrType { text, url, phone, wifi }

class GenerateScreen extends StatefulWidget {
  const GenerateScreen({super.key});

  @override
  State<GenerateScreen> createState() => _GenerateScreenState();
}

class _GenerateScreenState extends State<GenerateScreen> {
  final _text = TextEditingController();
  final _ssid = TextEditingController();
  final _password = TextEditingController();
  final GlobalKey _qrKey = GlobalKey();

  QrType _type = QrType.text;
  String _security = 'WPA';
  Color _color = Colors.black;
  double _size = 240;
  String? _qrData;

  @override
  void dispose() {
    _text.dispose();
    _ssid.dispose();
    _password.dispose();
    super.dispose();
  }

  String _label(QrType t) {
    switch (t) {
      case QrType.text:
        return 'Text';
      case QrType.url:
        return 'URL';
      case QrType.phone:
        return 'Phone';
      case QrType.wifi:
        return 'Wi-Fi';
    }
  }

  String? _buildData() {
    switch (_type) {
      case QrType.text:
        final t = _text.text.trim();
        return t.isEmpty ? null : t;
      case QrType.url:
        var t = _text.text.trim();
        if (t.isEmpty) return null;
        if (!t.startsWith('http://') && !t.startsWith('https://')) {
          t = 'https://$t';
        }
        return t;
      case QrType.phone:
        final t = _text.text.trim();
        return t.isEmpty ? null : 'tel:$t';
      case QrType.wifi:
        final s = _ssid.text.trim();
        if (s.isEmpty) return null;
        return 'WIFI:T:$_security;S:$s;P:${_password.text};;';
    }
  }

    void _generate() {
    final data = _buildData();
    if (data == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in the required field')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _qrData = data);
    HistoryService.add(HistoryItem(
      data: data,
      source: 'generated',
      time: DateTime.now(),
    ));
  }
  void _clear() {
    _text.clear();
    _ssid.clear();
    _password.clear();
    setState(() => _qrData = null);
  }

    // Takes a picture of the QR and saves it as a PNG in the temp folder
  Future<File?> _captureQr() async {
    final boundary =
        _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;

    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return null;

    final dir = await getTemporaryDirectory();
    final file =
        File('${dir.path}/qr_${DateTime.now().millisecondsSinceEpoch}.png');
    await file.writeAsBytes(bytes.buffer.asUint8List());
    return file;
  }

  Future<void> _shareQr() async {
    try {
      final file = await _captureQr();
      if (file == null) return;
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: 'My QR code'),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not share: $e')),
      );
    }
  }

    Future<void> _saveQr() async {
    try {
      final file = await _captureQr();
      if (file == null) return;
      await Gal.putImage(file.path, album: 'QR App');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to gallery')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save (allow gallery permission): $e')),
      );
    }
  }
  @override
  Widget build(BuildContext context) {
    final colors = <Color>[
      Colors.black,
      Colors.indigo,
      Colors.red.shade800,
      Colors.green.shade800,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Generate QR')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: QrType.values
                  .map((t) => ChoiceChip(
                        label: Text(_label(t)),
                        selected: _type == t,
                        onSelected: (_) => setState(() {
                          _type = t;
                          _qrData = null;
                        }),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 16),
            if (_type == QrType.wifi) ...[
              TextField(
                controller: _ssid,
                decoration: const InputDecoration(
                  labelText: 'Network name (SSID)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _security,
                decoration: const InputDecoration(
                  labelText: 'Security',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'WPA', child: Text('WPA/WPA2')),
                  DropdownMenuItem(value: 'WEP', child: Text('WEP')),
                  DropdownMenuItem(value: 'nopass', child: Text('None')),
                ],
                onChanged: (v) => setState(() => _security = v ?? 'WPA'),
              ),
            ] else
              TextField(
                controller: _text,
                maxLines: _type == QrType.text ? 3 : 1,
                keyboardType: _type == QrType.phone
                    ? TextInputType.phone
                    : TextInputType.text,
                decoration: InputDecoration(
                  labelText: _type == QrType.text
                      ? 'Text'
                      : _type == QrType.url
                          ? 'Website link'
                          : 'Phone number',
                  border: const OutlineInputBorder(),
                ),
              ),
            const SizedBox(height: 16),
            const Text('QR color'),
            const SizedBox(height: 8),
            Row(
              children: colors
                  .map((c) => GestureDetector(
                        onTap: () => setState(() => _color = c),
                        child: Container(
                          width: 40,
                          height: 40,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _color == c
                                  ? Colors.amber
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 16),
            Text('Size: ${_size.round()}'),
            Slider(
              value: _size,
              min: 150,
              max: 300,
              onChanged: (v) => setState(() => _size = v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _generate,
                    icon: const Icon(Icons.qr_code),
                    label: const Text('Generate'),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(onPressed: _clear, child: const Text('Clear')),
              ],
            ),
            const SizedBox(height: 24),
                        Center(
              child: _qrData != null
                  ? Column(
                      children: [
                        RepaintBoundary(
                          key: _qrKey,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: QrImageView(
                              data: _qrData!,
                              size: _size,
                              backgroundColor: Colors.white,
                              eyeStyle: QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: _color,
                              ),
                              dataModuleStyle: QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: _color,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: _saveQr,
                              icon: const Icon(Icons.download),
                              label: const Text('Save'),
                            ),
                            const SizedBox(width: 12),
                            FilledButton.tonalIcon(
                              onPressed: _shareQr,
                              icon: const Icon(Icons.share),
                              label: const Text('Share'),
                            ),
                          ],
                        ),
                      ],
                    )
                  : const Column(
                      children: [
                        SizedBox(height: 24),
                        Icon(Icons.qr_code_2, size: 100, color: Colors.black26),
                        SizedBox(height: 12),
                        Text(
                          'Your QR code will appear here',
                          style: TextStyle(color: Colors.black54),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}