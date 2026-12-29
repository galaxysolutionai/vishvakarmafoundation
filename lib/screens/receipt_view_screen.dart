import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../models/receipt.dart';
import '../services/app_store.dart';
import '../theme.dart';
import '../utils/amount_words.dart';
import '../utils/whatsapp.dart';
import '../widgets/premium_sheets.dart';
import '../widgets/signature_image.dart';

/// Same width as web receipt (zoom on phone).
const double receiptSlipWidth = 860;

class ReceiptViewScreen extends StatefulWidget {
  const ReceiptViewScreen({super.key, required this.receiptId});

  final String receiptId;

  @override
  State<ReceiptViewScreen> createState() => _ReceiptViewScreenState();
}

class _ReceiptViewScreenState extends State<ReceiptViewScreen> {
  final _boundaryKey = GlobalKey();
  final _transform = TransformationController();
  bool _sharing = false;

  void _fitToScreen() {
    _transform.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<File> _captureReceiptPng(Receipt r) async {
    await waitForSlipReady();
    if (!mounted) throw Exception('Receipt image is not ready.');
    final boundary = _boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) {
      throw Exception('Receipt image is not ready.');
    }
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw Exception('Failed to create image.');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/pahonch_${r.receiptNo}.png');
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    await assertShareFileReady(file);
    return file;
  }

  Future<String?> _askWhatsappNumber(String initial) {
    return showPremiumInputSheet(
      context,
      title: 'WhatsApp number',
      message:
          'Enter a number to send the receipt image to that chat. Leave empty to pick any contact in WhatsApp.',
      label: 'WhatsApp number',
      hint: '9876543210 or +91…',
      initialValue: initial,
      keyboardType: TextInputType.phone,
      secondaryLabel: 'Any number',
      confirmLabel: 'Send',
      icon: Icons.chat_rounded,
    );
  }

  Future<void> _shareWhatsapp(Receipt r) async {
    if (_sharing) return;
    try {
      String? phoneRaw = r.whatsapp.trim();
      if (phoneRaw.isEmpty) {
        final chosen = await _askWhatsappNumber('');
        if (chosen == null) return;
        phoneRaw = chosen;
      }

      final phone = phoneRaw.isEmpty ? null : normalizeWhatsappPhone(phoneRaw);
      if (phoneRaw.isNotEmpty &&
          (phone == null || !looksLikeWhatsappPhone(phoneRaw))) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid WhatsApp number.')),
        );
        return;
      }

      if (!mounted) return;
      setState(() => _sharing = true);

      final file = await _captureReceiptPng(r);
      final text =
          'વિશ્વકર્મા ફાઉન્ડેશન - મોરબી — Receipt ${r.receiptNo}\n${r.name} · ${formatInr(r.amount)}';

      await shareImageOnWhatsapp(
        text: text,
        imagePath: file.path,
        phoneRaw: phoneRaw,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final r = store.getReceipt(widget.receiptId);
    final creatorSig =
        r == null ? null : store.signatureForSavedReceipt(r);

    if (r == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Receipt')),
        body: const Center(child: Text('Receipt not found.')),
      );
    }

    return Stack(
      children: [
        Scaffold(
      backgroundColor: const Color(0xFFF5E6C4),
      appBar: AppBar(
        title: Text('Receipt ${r.receiptNo}'),
        actions: [
          IconButton(
            tooltip: 'Reset zoom',
            onPressed: _fitToScreen,
            icon: const Icon(Icons.fit_screen),
          ),
          if (_sharing)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Send on WhatsApp',
              onPressed: () => _shareWhatsapp(r),
              icon: const Icon(Icons.share_outlined),
            ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppInsets.pageH,
              8,
              AppInsets.pageH,
              4,
            ),
            child: Text(
              'Pinch to zoom / slide · view only',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: const Color(0xFFF5E6C4),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return InteractiveViewer(
                    transformationController: _transform,
                    minScale: 0.5,
                    maxScale: 4,
                    boundaryMargin: const EdgeInsets.all(80),
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: RepaintBoundary(
                              key: _boundaryKey,
                              child: ReceiptSlip(
                                receipt: r,
                                signatureBase64: creatorSig,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(AppInsets.pageH, 0, AppInsets.pageH, 12),
          child: FilledButton.icon(
            onPressed: _sharing ? null : () => _shareWhatsapp(r),
            icon: _sharing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.chat),
            label: Text(
              r.whatsapp.isEmpty
                  ? 'Share on WhatsApp'
                  : 'Send to WhatsApp (${r.whatsapp})',
            ),
          ),
        ),
      ),
        ),
        if (_sharing) const WhatsappPreparingOverlay(),
      ],
    );
  }
}

class ReceiptSlip extends StatelessWidget {
  const ReceiptSlip({
    super.key,
    required this.receipt,
    this.signatureBase64,
    this.signaturePreprocessed = false,
  });

  final Receipt receipt;
  /// Base64 [String] or already-processed transparent PNG [Uint8List].
  final Object? signatureBase64;
  final bool signaturePreprocessed;

  bool get _hasSignature {
    final sig = signatureBase64;
    if (sig == null) return false;
    if (sig is String) return sig.isNotEmpty;
    if (sig is List<int>) return sig.isNotEmpty;
    return true;
  }

  static const _line = Color(0xFFD4A017);

  Widget _value(String text, {int flex = 1}) {
    return Expanded(
      flex: flex,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _line, width: 1.5)),
        ),
        child: Text(
          text.isEmpty ? ' ' : text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          softWrap: true,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
            height: 1.25,
          ),
        ),
      ),
    );
  }

  Widget _label(String t) => Text(
        t,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
      );

  Widget _row(List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: children,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = receipt;
    final amountPlain = formatInr(r.amount).replaceFirst('₹ ', '');
    final words = amountToWords(r.amount);
    // Label already says રોકડા / ચેક નં. — if cheque/ref no. is filled,
    // show only the number (do not repeat ચેક / Cheque before it).
    final chequeNo = r.cheque.trim();
    final String payLine;
    if (chequeNo.isNotEmpty) {
      payLine = chequeNo;
    } else {
      payLine = r.payMode.isNotEmpty ? r.payMode : 'રોકડા';
    }

    return ColoredBox(
      color: const Color(0xFFFFF1D0),
      child: SizedBox(
        width: receiptSlipWidth,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1D0),
            border: Border.all(color: AppColors.header, width: 3.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Container(
              color: const Color(0xFFFFF1D0),
              foregroundDecoration: BoxDecoration(
                border: Border.all(color: _line, width: 3.5),
              ),
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
                // Header — maroon / gold
                ColoredBox(
                  color: AppColors.header,
                  child: Container(
                  padding: EdgeInsets.fromLTRB(
                  AppInsets.pageHMedium,
                  14,
                  AppInsets.pageHMedium,
                  16,
                ),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.headerDeep,
                        AppColors.header,
                        Color(0xFF9A2A2A),
                      ],
                      stops: [0.0, 0.55, 1.0],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top full-width: trust line left, PAN right
                      const Row(
                        children: [
                          Expanded(
                            child: Text(
                              'ટ્રસ્ટ રજી. નં. : ઇ-૧૪૩૧ / મોરબી. તા. ૦૯-૦૨-૨૦૧૮',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            'PAN No. : AACTV6816B',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Logo overlaid left; title/address/email truly centered
                      SizedBox(
                        height: 96,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 96),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'વિશ્વકર્મા ફાઉન્ડેશન - મોરબી',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                    ),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'લાતી પ્લોટ-૨, અમર ચોક, ગુજરાત રોલીંગ શટર્સની બાજુમાં, મોરબી. મો. : +૯૧ ૯૯૭૯૦ ૧૭૯૭૧',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xB3FFFFFF),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      height: 1.35,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'E-mail : vishwakarmafoundationmorbi@gmail.com',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xB3FFFFFF),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              child: Center(
                                child: Container(
                                  width: 86,
                                  height: 86,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white,
                                    border: Border.all(
                                      color: const Color(0xFFE8D48A),
                                      width: 2.5,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Image.asset(
                                    'assets/vishwakarma_logo.webp',
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            const Icon(
                                      Icons.account_balance,
                                      color: AppColors.header,
                                      size: 40,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                ),

                // Body
                Padding(
                  padding: EdgeInsets.fromLTRB(
                  AppInsets.pageHMedium,
                  18,
                  AppInsets.pageHMedium,
                  0,
                ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // પહોંચ નં | badge | તારીખ  (web row-center)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _label('પહોંચ નંબર :'),
                                  const SizedBox(width: 8),
                                  _value(r.receiptNo),
                                ],
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 22, vertical: 4),
                                color: AppColors.header,
                                child: const Text(
                                  'પહોંચ',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _label('તારીખ :'),
                                  const SizedBox(width: 8),
                                  _value(r.date),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      _row([
                        _label('શ્રીમાન,'),
                        const SizedBox(width: 8),
                        _value(r.name, flex: 3),
                        const SizedBox(width: 12),
                        _label('ગામ :'),
                        const SizedBox(width: 8),
                        _value(r.village, flex: 2),
                      ]),

                      _row([
                        _label('આપના તરફથી રૂા.'),
                        const SizedBox(width: 8),
                        _value(amountPlain, flex: 2),
                        const SizedBox(width: 12),
                        _label('અંકે રૂા.'),
                        const SizedBox(width: 8),
                        _value(words, flex: 3),
                      ]),

                      _row([
                        _label('આજ રોજ રોકડા / ચેક નં.'),
                        const SizedBox(width: 8),
                        _value(payLine, flex: 3),
                        const SizedBox(width: 12),
                        _label('મોબાઇલ નં. :'),
                        const SizedBox(width: 8),
                        _value(r.whatsapp.trim(), flex: 2),
                      ]),

                      const Text(
                        'થી મળ્યા છે. જે બદલ આપનો આભાર.',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'ફોર, વિશ્વકર્મા ફાઉન્ડેશન-મોરબી',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Footer — web 3-column
                Padding(
                  padding: EdgeInsets.fromLTRB(
                  AppInsets.pageHMedium,
                  2,
                  AppInsets.pageHMedium,
                  8,
                ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        flex: 11,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 52,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    width: 52,
                                    decoration: const BoxDecoration(
                                      color: AppColors.header,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: const Text(
                                      'રૂા.',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Container(
                                      margin: const EdgeInsets.only(left: 0),
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        border: Border(
                                          top: BorderSide(
                                              color: AppColors.header,
                                              width: 2),
                                          right: BorderSide(
                                              color: AppColors.header,
                                              width: 2),
                                          bottom: BorderSide(
                                              color: AppColors.header,
                                              width: 2),
                                        ),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        formatInr(r.amount),
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.headerDeep,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'ચેક સ્વીકારાયે જમા કરવામાં આવશે.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 12,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          decoration: BoxDecoration(
                            border:
                                Border.all(color: AppColors.header, width: 2),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.white, AppColors.box],
                            ),
                          ),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'TRUST ACCOUNT DETAILS',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.headerDeep,
                                ),
                              ),
                              SizedBox(height: 4),
                              Divider(height: 1, color: Color(0xFFD4A017)),
                              SizedBox(height: 6),
                              Text(
                                'Bank : Axis Bank - Morbi Branch\n'
                                'A/c. Name : Vishwakarma Foundation\n'
                                'A/c. No. : 925020035881131\n'
                                'IFSC Code : UTIB0000662',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.45,
                                  color: AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 9,
                        child: Column(
                          children: [
                            if (_hasSignature)
                              SignatureImage(
                                base64OrBytes: signatureBase64!,
                                height: 56,
                                preprocessed: signaturePreprocessed,
                              )
                            else
                              Container(
                                height: 56,
                                decoration: const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: _line,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 8),
                            const Text(
                              'ટ્રસ્ટીશ્રી / મેનેજરશ્રી',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const Padding(
                  padding: EdgeInsets.only(bottom: 12, top: 4),
                  child: Center(
                    child: Text(
                      'આગળ',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }
}

