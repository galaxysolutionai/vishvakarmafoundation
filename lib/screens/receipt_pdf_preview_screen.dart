import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../theme.dart';

class ReceiptPdfPreviewScreen extends StatelessWidget {
  const ReceiptPdfPreviewScreen({
    super.key,
    required this.pdfBytes,
    this.title = 'Receipts PDF',
    this.fileName = 'Vishwakarma_Receipt.pdf',
  });

  final Uint8List pdfBytes;
  final String title;
  final String fileName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5E6C4),
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Share / Save',
            onPressed: () async {
              await Printing.sharePdf(
                bytes: pdfBytes,
                filename: fileName,
              );
            },
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            tooltip: 'Print',
            onPressed: () async {
              await Printing.layoutPdf(
                onLayout: (_) async => pdfBytes,
              );
            },
            icon: const Icon(Icons.print_outlined),
          ),
        ],
      ),
      body: PdfPreview(
        build: (_) async => pdfBytes,
        pdfFileName: fileName,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
        initialPageFormat: PdfPageFormat.a4,
        scrollViewDecoration: const BoxDecoration(
          color: Color(0xFFF5E6C4),
        ),
        pdfPreviewPageDecoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Color(0x337B1717),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        actionBarTheme: const PdfActionBarTheme(
          backgroundColor: AppColors.header,
          iconColor: Colors.white,
          textStyle: TextStyle(color: Colors.white),
        ),
      ),
    );
  }
}
