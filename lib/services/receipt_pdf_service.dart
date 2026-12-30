import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/receipt.dart';
import '../screens/receipt_view_screen.dart';
import '../services/app_store.dart';
import '../widgets/signature_image.dart';

/// Builds an A4 PDF with 2 receipts per page and a cut line between them.
class ReceiptPdfService {
  ReceiptPdfService._();

  /// e.g. Vishwakarma_Receipt_Yash_Parmar.pdf
  static String fileNameForCreator(String? creatorName) {
    var raw = (creatorName ?? '').trim();
    if (raw.isEmpty) raw = 'user';
    raw = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '')
        .replaceAll(RegExp(r'\s+'), '_');
    if (raw.isEmpty) raw = 'user';
    return 'Vishwakarma_Receipt_$raw.pdf';
  }

  static Future<Uint8List> buildPdf({
    required BuildContext context,
    required List<Receipt> receipts,
    required AppStore store,
    List<Receipt> loadAfter = const [],
    void Function(int done, int total)? onProgress,
  }) async {
    if (receipts.isEmpty && loadAfter.isEmpty) {
      throw Exception('No receipts to export.');
    }

    // Warm logo once — later slips skip cold image decode.
    await precacheImage(
      const AssetImage('assets/vishwakarma_logo.webp'),
      context,
    );

    final images = await _captureAllSlips(
      context: context,
      receipts: receipts,
      loadAfter: loadAfter,
      store: store,
      onProgress: onProgress,
    );

    final doc = pw.Document();
    const perPage = 2;
    final pageFormat = PdfPageFormat.a4;

    for (var i = 0; i < images.length; i += perPage) {
      final chunk = images.skip(i).take(perPage).toList();
      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          // Tight margins so slips use more of the A4 width.
          margin: const pw.EdgeInsets.fromLTRB(8, 10, 8, 10),
          build: (ctx) {
            const marginV = 10.0;
            // White band between the two slips, with the cut line inside it.
            const gapH = 46.0;
            final contentH = pageFormat.height - marginV * 2;
            final gaps = chunk.length > 1 ? chunk.length - 1 : 0;
            // Always size for 2 slots so a leftover single receipt stays
            // the same size at the top instead of stretching.
            final slotH = (contentH - gaps * gapH) / perPage;

            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                for (var j = 0; j < chunk.length; j++) ...[
                  pw.SizedBox(
                    height: slotH,
                    width: double.infinity,
                    child: pw.FittedBox(
                      fit: pw.BoxFit.contain,
                      // Sit each slip against the gap so the white space
                      // stays between them.
                      alignment: j == 0
                          ? pw.Alignment.bottomCenter
                          : pw.Alignment.topCenter,
                      child: pw.Image(pw.MemoryImage(chunk[j])),
                    ),
                  ),
                  if (j < chunk.length - 1) _cutLine(gapH),
                ],
              ],
            );
          },
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _cutLine(double height) {
    return pw.SizedBox(
      height: height,
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Divider(
            height: 10,
            thickness: 1.2,
            color: PdfColors.grey800,
            borderStyle: const pw.BorderStyle(pattern: <int>[12, 6]),
          ),
          pw.Center(
            child: pw.Text(
              'cut',
              style: const pw.TextStyle(
                fontSize: 10,
                color: PdfColors.grey800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> sharePdf({
    required BuildContext context,
    required List<Receipt> receipts,
    required AppStore store,
    void Function(int done, int total)? onProgress,
    String? fileName,
  }) async {
    final bytes = await buildPdf(
      context: context,
      receipts: receipts,
      store: store,
      onProgress: onProgress,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: fileName ??
          fileNameForCreator(store.currentUser?.labelName),
    );
  }

  /// One off-screen overlay reused for every slip (much faster than
  /// insert/remove + long delays per receipt).
  static Future<List<Uint8List>> _captureAllSlips({
    required BuildContext context,
    required List<Receipt> receipts,
    List<Receipt> loadAfter = const [],
    required AppStore store,
    void Function(int done, int total)? onProgress,
  }) async {
    // Start with currently loaded receipts, then add the rest one by one.
    final queue = <Receipt>[...receipts, ...loadAfter];
    if (queue.isEmpty) {
      throw Exception('No receipts to export.');
    }
    // Pre-process signatures so capture never races empty SignatureImage.
    final sigCache = <String, Uint8List>{};
    Future<Uint8List?> preparedSig(Receipt r) async {
      // Prefer receipt-locked Sig # image; memory cache avoids repeat work.
      final raw = store.signatureForSavedReceipt(r);
      if (raw == null || raw.isEmpty) return null;
      final cacheKey = r.signatureNo > 0 ? 'no:${r.signatureNo}' : raw;
      final cached = sigCache[cacheKey];
      if (cached != null) return cached;
      final ready = await SignatureImage.prepareTransparentPng(raw);
      sigCache[cacheKey] = ready;
      return ready;
    }

    final boundaryKey = GlobalKey();
    final firstSig = await preparedSig(queue.first);
    final slipNotifier = ValueNotifier<Widget>(
      ReceiptSlip(
        receipt: queue.first,
        signatureBase64: firstSig,
        signaturePreprocessed: firstSig != null,
      ),
    );

    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -receiptSlipWidth - 80,
        top: 0,
        child: Material(
          type: MaterialType.transparency,
          child: RepaintBoundary(
            key: boundaryKey,
            child: ValueListenableBuilder<Widget>(
              valueListenable: slipNotifier,
              builder: (_, child, __) => child,
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);

    final out = <Uint8List>[];
    try {
      for (var i = 0; i < queue.length; i++) {
        final r = queue[i];
        final sig = i == 0 ? firstSig : await preparedSig(r);
        if (sig != null) {
          await precacheImage(MemoryImage(sig), context);
        }
        slipNotifier.value = ReceiptSlip(
          receipt: r,
          signatureBase64: sig,
          signaturePreprocessed: sig != null,
        );

        // First slip: wait for layout + logo. Later: 2 frames.
        if (i == 0) {
          await WidgetsBinding.instance.endOfFrame;
          await Future<void>.delayed(const Duration(milliseconds: 60));
          await WidgetsBinding.instance.endOfFrame;
        } else {
          await WidgetsBinding.instance.endOfFrame;
          await WidgetsBinding.instance.endOfFrame;
        }

        final boundary = boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
        if (boundary == null) {
          throw Exception('Could not render receipt for PDF.');
        }

        // 1.5 is enough for A4 (2 slips/page) and much faster than 2.2 PNG.
        final image = await boundary.toImage(pixelRatio: 1.5);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data == null) {
          throw Exception('Failed to capture receipt image.');
        }
        out.add(data.buffer.asUint8List());
        onProgress?.call(i + 1, queue.length);
        // Remaining receipts after the loaded page are added one by one.
        if (i + 1 >= receipts.length && i + 1 < queue.length) {
          await Future<void>.delayed(const Duration(milliseconds: 16));
        }
      }
    } finally {
      entry.remove();
      slipNotifier.dispose();
    }
    return out;
  }
}
