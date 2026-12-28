import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

/// Shares a receipt (the part of the screen wrapped in a RepaintBoundary)
/// as a PNG image or as a PDF.
class ReceiptShare {
  static Future<Uint8List?> _png(GlobalKey key) async {
    final ctx = key.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderRepaintBoundary) return null;
    final img = await box.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  static String _safe(String ref) {
    final s = ref.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return s.isEmpty ? 'receipt' : s;
  }

  static Future<void> _send(BuildContext context, Uint8List bytes, String name, String mime) async {
    final file = File('${Directory.systemTemp.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: mime)],
      text: 'Mamash Pay receipt',
    ));
  }

  static void _fail(ScaffoldMessengerState messenger) {
    messenger.showSnackBar(const SnackBar(content: Text('Could not share the receipt. Please try again.')));
  }

  static Future<void> image(BuildContext context, GlobalKey key, String ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final png = await _png(key);
      if (png == null) return _fail(messenger);
      if (!context.mounted) return;
      await _send(context, png, 'Mamash-Receipt-${_safe(ref)}.png', 'image/png');
    } catch (_) {
      _fail(messenger);
    }
  }

  static Future<void> pdf(BuildContext context, GlobalKey key, String ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final png = await _png(key);
      if (png == null) return _fail(messenger);
      final doc = pw.Document();
      final image = pw.MemoryImage(png);
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
      ));
      final bytes = await doc.save();
      if (!context.mounted) return;
      await _send(context, bytes, 'Mamash-Receipt-${_safe(ref)}.pdf', 'application/pdf');
    } catch (_) {
      _fail(messenger);
    }
  }
}
