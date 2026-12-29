import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../models/bill.dart';
import '../services/app_store.dart';
import '../theme.dart';
import '../utils/amount_words.dart';
import '../widgets/premium_sheets.dart';
import '../utils/whatsapp.dart';
import 'receipt_view_screen.dart' show receiptSlipWidth;

/// Printable bill slip — same width & header style as [ReceiptSlip].
class BillSlip extends StatelessWidget {
  const BillSlip({super.key, required this.bill});

  final Bill bill;

  static const _line = Color(0xFFD4A017);

  static String _qtyLabel(double q) {
    if (q == q.truncateToDouble()) return q.toInt().toString();
    return q.toStringAsFixed(2);
  }

  static String _rateLabel(double r) {
    if (r == r.truncateToDouble()) return r.toInt().toString();
    return r.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final b = bill;

    return ColoredBox(
      color: const Color(0xFFFFF1D0),
      child: SizedBox(
        width: receiptSlipWidth,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1D0),
            border: Border.all(color: AppColors.header, width: 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _foundationHeader(),
              Padding(
                padding: EdgeInsets.fromLTRB(
                AppInsets.pageHMedium,
                16,
                AppInsets.pageHMedium,
                10,
              ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Bill no. : ${b.billNo}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    Text(
                      'Date : ${b.date}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _line, thickness: 1.5),
              Padding(
                padding: EdgeInsets.fromLTRB(AppInsets.pageH, 14, AppInsets.pageH, 8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: _line, width: 1.5),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: Table(
                      border: TableBorder(
                        horizontalInside: BorderSide(
                          color: _line.withValues(alpha: 0.55),
                        ),
                        verticalInside: BorderSide(
                          color: _line.withValues(alpha: 0.35),
                        ),
                      ),
                      columnWidths: const {
                        0: FlexColumnWidth(4.2),
                        1: FlexColumnWidth(1.1),
                        2: FlexColumnWidth(1.6),
                        3: FlexColumnWidth(1.9),
                      },
                      defaultVerticalAlignment:
                          TableCellVerticalAlignment.middle,
                      children: [
                        TableRow(
                          decoration: const BoxDecoration(
                            color: AppColors.header,
                          ),
                          children: _tableHead(const [
                            'Item',
                            'Qty',
                            'Rate (₹)',
                            'Amount',
                          ]),
                        ),
                        ...b.items.asMap().entries.map((entry) {
                          final it = entry.value;
                          return TableRow(
                            decoration: BoxDecoration(
                              color: entry.key.isEven
                                  ? Colors.white.withValues(alpha: 0.35)
                                  : null,
                            ),
                            children: [
                              _tableCell(it.name),
                              _tableCell(
                                _qtyLabel(it.quantity),
                                center: true,
                              ),
                              _tableCell(
                                _rateLabel(it.rupees),
                                alignRight: true,
                              ),
                              _tableCell(
                                formatInr(it.lineTotal).replaceFirst('₹ ', ''),
                                alignRight: true,
                                bold: true,
                              ),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(AppInsets.pageH, 6, AppInsets.pageH, 14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: BoxDecoration(
                    color: AppColors.header,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x337B1717),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        formatInr(b.total),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFFFF1D0),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1, color: _line, thickness: 1.5),
              Padding(
                padding: EdgeInsets.fromLTRB(
                AppInsets.pageHMedium,
                14,
                AppInsets.pageHMedium,
                18,
              ),
                child: Text(
                  'Created By : ${b.creatorLabel}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _foundationHeader() {
    return ColoredBox(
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
                          errorBuilder: (context, error, stackTrace) =>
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
    );
  }

  List<Widget> _tableHead(List<String> labels) {
    return labels
        .map(
          (t) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            child: Text(
              t,
              textAlign: t == 'Qty' || t == 'Rate (₹)'
                  ? TextAlign.center
                  : t == 'Amount'
                      ? TextAlign.right
                      : TextAlign.left,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: Colors.white,
              ),
            ),
          ),
        )
        .toList();
  }

  Widget _tableCell(
    String text, {
    bool center = false,
    bool alignRight = false,
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      child: Text(
        text,
        textAlign: center
            ? TextAlign.center
            : alignRight
                ? TextAlign.right
                : TextAlign.left,
        style: TextStyle(
          fontSize: 15,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          color: AppColors.ink,
          height: 1.25,
        ),
      ),
    );
  }
}

class BillViewScreen extends StatefulWidget {
  const BillViewScreen({
    super.key,
    required this.billId,
    this.initialBill,
  });

  final String billId;
  /// Shown immediately after create (before Firestore list sync).
  final Bill? initialBill;

  @override
  State<BillViewScreen> createState() => _BillViewScreenState();
}

class _BillViewScreenState extends State<BillViewScreen> {
  final _boundaryKey = GlobalKey();
  final _transform = TransformationController();
  bool _sharing = false;
  bool _paymentBusy = false;

  Future<void> _confirmPaymentStatus(Bill bill, bool paid) async {
    if (_paymentBusy) return;

    final ok = await showPremiumConfirmSheet(
      context,
      title: paid ? 'Mark bill as Paid?' : 'Mark bill as Unpaid?',
      message: paid
          ? 'Bill ${bill.billNo} · ${formatInr(bill.total)}\n'
              'Staff will only be able to view this bill after it is paid.'
          : 'Bill ${bill.billNo} · ${formatInr(bill.total)}\n'
              'Staff will be able to edit or delete this bill again.',
      confirmLabel: paid ? 'Mark Paid' : 'Mark Unpaid',
      icon: paid ? Icons.check_circle_outline_rounded : Icons.schedule_rounded,
    );
    if (ok != true || !mounted) return;

    setState(() => _paymentBusy = true);
    try {
      await context.read<AppStore>().setBillPaymentStatus(
            id: bill.id,
            paid: paid,
          );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _paymentBusy = false);
    }
  }

  void _fitToScreen() {
    _transform.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<File> _captureBillPng(Bill b) async {
    await waitForSlipReady();
    if (!mounted) throw Exception('Bill image is not ready.');
    final boundary = _boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) {
      throw Exception('Bill image is not ready.');
    }
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw Exception('Failed to create image.');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/bill_${b.billNo}.png');
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    await assertShareFileReady(file);
    return file;
  }

  Future<String?> _askWhatsappNumber() {
    return showPremiumInputSheet(
      context,
      title: 'WhatsApp number',
      message:
          'Enter a number to send the bill image to that chat. Leave empty to pick any contact in WhatsApp.',
      label: 'WhatsApp number',
      hint: '9876543210 or +91…',
      initialValue: '',
      keyboardType: TextInputType.phone,
      secondaryLabel: 'Any number',
      confirmLabel: 'Send',
      icon: Icons.chat_rounded,
    );
  }

  Future<void> _shareBill(Bill b) async {
    if (_sharing) return;
    try {
      final chosen = await _askWhatsappNumber();
      if (chosen == null) return;

      final phoneRaw = chosen.trim();
      final phone =
          phoneRaw.isEmpty ? null : normalizeWhatsappPhone(phoneRaw);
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

      final file = await _captureBillPng(b);
      final text =
          'વિશ્વકર્મા ફાઉન્ડેશન - મોરબી — Bill ${b.billNo}\n${formatInr(b.total)}';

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
    final bill =
        store.getBill(widget.billId, orElse: widget.initialBill);

    if (bill == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Bill')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Bill not found.\nIf this keeps happening, check Firestore '
              'rules for the bills collection.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final isAdmin = store.currentUser?.isAdmin == true;

    return Stack(
      children: [
        Scaffold(
      backgroundColor: const Color(0xFFF5E6C4),
      appBar: AppBar(
        title: Text('Bill ${bill.billNo}'),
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
              tooltip: 'Share on WhatsApp',
              onPressed: () => _shareBill(bill),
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
          Padding(
            padding: EdgeInsets.fromLTRB(AppInsets.pageH, 0, AppInsets.pageH, 8),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0x44D4A017)),
                ),
                child: Row(
                  children: [
                    Icon(
                      bill.isPaid
                          ? Icons.check_circle_outline_rounded
                          : Icons.schedule_rounded,
                      size: 20,
                      color: bill.isPaid
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFFE65100),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Status: ${bill.paymentLabel}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: bill.isPaid
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFE65100),
                      ),
                    ),
                    if (isAdmin) ...[
                      const Spacer(),
                      if (_paymentBusy)
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else ...[
                        OutlinedButton(
                          onPressed: bill.isUnpaid
                              ? null
                              : () => _confirmPaymentStatus(bill, false),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          child: const Text('Unpaid'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: bill.isPaid
                              ? null
                              : () => _confirmPaymentStatus(bill, true),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          child: const Text('Paid'),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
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
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: FittedBox(
                          fit: BoxFit.fitWidth,
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              AppInsets.pageH,
                              8,
                              AppInsets.pageH,
                              12,
                            ),
                            child: RepaintBoundary(
                              key: _boundaryKey,
                              child: BillSlip(bill: bill),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (bill.isPaid && !isAdmin)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Paid bill — view only',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _sharing ? null : () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _sharing ? null : () => _shareBill(bill),
                  icon: _sharing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.share_outlined),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
            ],
          ),
        ),
      ),
        ),
        if (_sharing)
          const WhatsappPreparingOverlay(label: 'Preparing bill…'),
      ],
    );
  }
}