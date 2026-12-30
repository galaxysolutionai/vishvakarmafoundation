import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/receipt.dart';
import '../services/app_store.dart';
import '../services/receipt_pdf_service.dart';
import '../theme.dart';
import '../utils/amount_words.dart';
import '../utils/whatsapp.dart';
import '../widgets/premium_sheets.dart';
import 'receipt_form_screen.dart';
import 'receipt_pdf_preview_screen.dart';
import 'receipt_view_screen.dart';

class ReceiptListScreen extends StatefulWidget {
  const ReceiptListScreen({super.key});

  @override
  State<ReceiptListScreen> createState() => _ReceiptListScreenState();
}

class _ReceiptListScreenState extends State<ReceiptListScreen> {
  static const _pageSize = 10;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';
  int _visibleCount = _pageSize;

  /// all | રોકડા | ચેક | UPI
  String _payFilter = 'all';
  bool _pdfBusy = false;
  String _pdfProgress = '';

  bool get _filterActive => _payFilter != 'all';

  String get _filterLabel {
    switch (_payFilter) {
      case 'રોકડા':
        return 'Cash';
      case 'ચેક':
        return 'Cheque';
      case 'UPI':
        return 'UPI';
      default:
        return 'All';
    }
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _resetPage() {
    _visibleCount = _pageSize;
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  void _loadMore() {
    final store = context.read<AppStore>();
    final total = _filteredReceipts(store.receipts).length;
    if (_visibleCount >= total) return;
    setState(() {
      _visibleCount = (_visibleCount + _pageSize).clamp(0, total);
    });
  }

  List<Receipt> _filteredReceipts(List<Receipt> all) {
    final q = _query.trim().toLowerCase();
    final isPhoneQuery = RegExp(r'^[0-9+\s()\-]+$').hasMatch(q);
    final phoneQuery = isPhoneQuery ? q.replaceAll(RegExp(r'[^0-9]'), '') : '';
    return all
        .where((r) {
          if (_payFilter != 'all' && r.payMode != _payFilter) return false;
          if (q.isEmpty || r.name.toLowerCase().contains(q)) return true;
          if (phoneQuery.isEmpty) return false;
          final mobile = r.whatsapp.replaceAll(RegExp(r'[^0-9]'), '');
          if (mobile.isEmpty) return false;
          return mobile.contains(phoneQuery) ||
              normalizeWhatsappPhone(mobile).contains(phoneQuery);
        })
        .toList(growable: false);
  }

  Future<void> _generatePdf(List<Receipt> receipts) async {
    if (_pdfBusy) return;
    if (receipts.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No receipts to export.')));
      return;
    }
    final loadedCount = _visibleCount.clamp(0, receipts.length);
    final loaded = receipts.take(loadedCount).toList(growable: false);
    final remaining = receipts.skip(loadedCount).toList(growable: false);
    setState(() {
      _pdfBusy = true;
      _pdfProgress = '0 / ${receipts.length}';
    });
    try {
      final store = context.read<AppStore>();
      final bytes = await ReceiptPdfService.buildPdf(
        context: context,
        receipts: loaded,
        loadAfter: remaining,
        store: store,
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() => _pdfProgress = '$done / $total');
        },
      );
      if (!mounted) return;
      final creatorName =
          store.currentUser?.labelName ?? store.currentUser?.email ?? 'user';
      final fileName = ReceiptPdfService.fileNameForCreator(creatorName);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReceiptPdfPreviewScreen(
            pdfBytes: bytes,
            title: 'PDF · ${receipts.length} receipts',
            fileName: fileName,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _pdfBusy = false;
          _pdfProgress = '';
        });
      }
    }
  }

  Future<void> _openPayFilterSheet() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Color(0xFFFFF8EA),
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            boxShadow: [
              BoxShadow(
                color: Color(0x337B1717),
                blurRadius: 24,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
              AppInsets.pageHMedium,
              10,
              AppInsets.pageHMedium,
              18,
            ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0x66D4A017),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Filter by payment',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.headerDeep,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _FilterChip(
                        label: 'All',
                        selected: _payFilter == 'all',
                        selectedBg: AppColors.header,
                        selectedFg: Colors.white,
                        onTap: () => Navigator.pop(ctx, 'all'),
                      ),
                      _FilterChip(
                        label: 'Cash',
                        selected: _payFilter == 'રોકડા',
                        selectedBg: const Color(0xFFE65100),
                        selectedFg: Colors.white,
                        idleBg: const Color(0xFFFFF3E0),
                        idleFg: const Color(0xFFE65100),
                        idleBorder: const Color(0xFFFFCC80),
                        onTap: () => Navigator.pop(ctx, 'રોકડા'),
                      ),
                      _FilterChip(
                        label: 'Cheque',
                        selected: _payFilter == 'ચેક',
                        selectedBg: const Color(0xFF1565C0),
                        selectedFg: Colors.white,
                        idleBg: const Color(0xFFE3F2FD),
                        idleFg: const Color(0xFF1565C0),
                        idleBorder: const Color(0xFF90CAF9),
                        onTap: () => Navigator.pop(ctx, 'ચેક'),
                      ),
                      _FilterChip(
                        label: 'UPI',
                        selected: _payFilter == 'UPI',
                        selectedBg: const Color(0xFF2E7D32),
                        selectedFg: Colors.white,
                        idleBg: const Color(0xFFE8F5E9),
                        idleFg: const Color(0xFF2E7D32),
                        idleBorder: const Color(0xFFA5D6A7),
                        onTap: () => Navigator.pop(ctx, 'UPI'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (selected == null || !mounted) return;
    setState(() {
      _payFilter = selected;
      _resetPage();
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final all = store.receipts;
    final receipts = _filteredReceipts(all);
    final visibleCount = _visibleCount.clamp(0, receipts.length);
    final visibleReceipts =
        receipts.take(visibleCount).toList(growable: false);
    final hasMore = visibleCount < receipts.length;
    final totalCount = receipts.length;
    final totalAmount = receipts.fold<double>(0, (sum, r) => sum + r.amount);
    if (hasMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        if (_scroll.position.maxScrollExtent <= 0) _loadMore();
      });
    }

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppInsets.pageH,
            12,
            AppInsets.pageH,
            8,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() {
                    _query = v;
                    _resetPage();
                  }),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search by name or mobile…',
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.muted,
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            onPressed: () {
                              _search.clear();
                              setState(() {
                                _query = '';
                                _resetPage();
                              });
                            },
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0x33D4A017)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0x33D4A017)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppColors.accent,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: _filterActive ? AppColors.header : Colors.white,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: _openPayFilterSheet,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _filterActive
                            ? AppColors.header
                            : const Color(0x33D4A017),
                      ),
                    ),
                    child: Icon(
                      Icons.filter_list_rounded,
                      color: _filterActive
                          ? Colors.white
                          : AppColors.headerDeep,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_filterActive)
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppInsets.pageHMedium,
              0,
              AppInsets.pageHMedium,
              6,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Showing: $_filterLabel',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(AppInsets.pageH, 0, AppInsets.pageH, 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F0FE),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF90CAF9)),
                ),
                child: Text(
                  '$totalCount receipt${totalCount == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1565C0),
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3D6),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFD4A017)),
                ),
                child: Text(
                  'Total ${formatInr(totalAmount)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.headerDeep,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: !store.receiptsReady
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text(
                        'Loading receipts…',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              : all.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No receipts yet.\nCreate one from New form.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 16),
                    ),
                  ),
                )
              : receipts.isEmpty
              ? const Center(
                  child: Text(
                    'No matching receipts found.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                )
              : ListView.separated(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(
                    AppInsets.pageH,
                    4,
                    AppInsets.pageH,
                    16,
                  ),
                  itemCount: visibleReceipts.length + (hasMore ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    if (i >= visibleReceipts.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: Column(
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.4),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Loading more receipts…',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final r = visibleReceipts[i];
                    return _PremiumReceiptCard(
                      receipt: r,
                      canEdit: store.canEdit,
                      canDelete: store.canDelete,
                      onView: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ReceiptViewScreen(receiptId: r.id),
                          ),
                        );
                      },
                      onEdit: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ReceiptFormScreen(editId: r.id),
                          ),
                        );
                      },
                      onDelete: () => _confirmDelete(context, store, r),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(AppInsets.pageH, 4, AppInsets.pageH, 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _pdfBusy || receipts.isEmpty
                    ? null
                    : () => _generatePdf(receipts),
                icon: _pdfBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 20),
                label: Text(
                  _pdfBusy ? 'Generating… $_pdfProgress' : 'Generate PDF',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppStore store,
    Receipt r,
  ) async {
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Delete receipt?',
      message:
          'Delete receipt ${r.receiptNo} (${r.name})?\nThis cannot be undone.',
      confirmLabel: 'Delete',
      icon: Icons.delete_outline_rounded,
      destructive: true,
    );
    if (ok != true || !context.mounted) return;
    try {
      await store.deleteReceipt(r.id);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }
}

Future<void> _showReceiptActions(
  BuildContext context, {
  required bool canEdit,
  required bool canDelete,
  required VoidCallback onView,
  required VoidCallback onEdit,
  required VoidCallback onDelete,
}) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Color(0xFFFFF8EA),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [
            BoxShadow(
              color: Color(0x337B1717),
              blurRadius: 24,
              offset: Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
            AppInsets.pageH,
            10,
            AppInsets.pageH,
            18,
          ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0x66D4A017),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Receipt options',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.headerDeep,
                  ),
                ),
                const SizedBox(height: 12),
                _ActionTile(
                  icon: Icons.visibility_outlined,
                  label: 'View',
                  color: AppColors.headerDeep,
                  onTap: () => Navigator.pop(ctx, 'view'),
                ),
                if (canEdit) ...[
                  const SizedBox(height: 8),
                  _ActionTile(
                    icon: Icons.edit_outlined,
                    label: 'Edit',
                    color: const Color(0xFF1565C0),
                    onTap: () => Navigator.pop(ctx, 'edit'),
                  ),
                ],
                if (canDelete) ...[
                  const SizedBox(height: 8),
                  _ActionTile(
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete',
                    color: const Color(0xFFB71C1C),
                    onTap: () => Navigator.pop(ctx, 'delete'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
  if (action == 'view') onView();
  if (action == 'edit') onEdit();
  if (action == 'delete') onDelete();
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x44D4A017)),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.chevron_right_rounded,
                color: color.withValues(alpha: 0.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReceiptCardName extends StatelessWidget {
  const _ReceiptCardName({
    required this.name,
    required this.maxWidth,
  });

  final String name;
  final double maxWidth;

  static const _style = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w800,
    color: Color(0xFF1A2A40),
    height: 1.25,
  );

  @override
  Widget build(BuildContext context) {
    final display = name.isEmpty ? '—' : name;
    final painter = TextPainter(
      text: TextSpan(text: display, style: _style),
      maxLines: 2,
      textDirection: Directionality.of(context),
    )..layout(maxWidth: maxWidth);
    final singleLine = painter.computeLineMetrics().length <= 1;

    return Align(
      alignment: singleLine ? Alignment.centerLeft : Alignment.topLeft,
      child: Text(
        display,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: _style,
      ),
    );
  }
}

class _PremiumReceiptCard extends StatelessWidget {
  const _PremiumReceiptCard({
    required this.receipt,
    required this.canEdit,
    required this.canDelete,
    required this.onView,
    required this.onEdit,
    required this.onDelete,
  });

  final Receipt receipt;
  final bool canEdit;
  final bool canDelete;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final r = receipt;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x44D4A017)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x147B1717),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onView,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 7, 6, 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Approximate width for name line-count (badge + gaps + amount rail).
                const leftRail = 48.0;
                const rightRail = 60.0;
                const gaps = 10.0 + 4.0;
                final nameMaxWidth =
                    (constraints.maxWidth - leftRail - rightRail - gaps)
                        .clamp(48.0, double.infinity);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _ReceiptBadge(number: r.receiptNo),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(height: 6),
                                  _PayModeChip(payMode: r.payMode),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _ReceiptCardName(
                                    name: r.name,
                                    maxWidth: nameMaxWidth,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                              children: [
                                const Icon(
                                  Icons.phone_outlined,
                                  size: 13,
                                  color: AppColors.header,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  r.whatsapp.trim().isEmpty
                                      ? '—'
                                      : r.whatsapp.trim(),
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.1,
                                    color: Color(0xFF2A3340),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (r.village.trim().isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Tooltip(
                                      message: r.village.trim(),
                                      child: _CityChip(city: r.village),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _AmountChip(amount: r.amount),
                          _ReceiptOverflowMenu(
                            canEdit: canEdit,
                            canDelete: canDelete,
                            onView: onView,
                            onEdit: onEdit,
                            onDelete: onDelete,
                          ),
                        ],
                      ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 8, bottom: 3),
                      child: Divider(height: 1, color: Color(0x33D4A017)),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.person_outline_rounded,
                          size: 13,
                          color: AppColors.header,
                          semanticLabel: 'Created by',
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            r.creatorLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              color: AppColors.header,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 12,
                          color: AppColors.header,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          r.date,
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 11.5,
                            height: 1.1,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF2A3340),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.selectedBg,
    required this.selectedFg,
    required this.onTap,
    this.idleBg = Colors.white,
    this.idleFg = AppColors.headerDeep,
    this.idleBorder = const Color(0x33D4A017),
  });

  final String label;
  final bool selected;
  final Color selectedBg;
  final Color selectedFg;
  final Color idleBg;
  final Color idleFg;
  final Color idleBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? selectedBg : idleBg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? selectedBg : idleBorder),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.1,
              color: selected ? selectedFg : idleFg,
            ),
          ),
        ),
      ),
    );
  }
}

class _ReceiptOverflowMenu extends StatelessWidget {
  const _ReceiptOverflowMenu({
    required this.canEdit,
    required this.canDelete,
    required this.onView,
    required this.onEdit,
    required this.onDelete,
  });

  final bool canEdit;
  final bool canDelete;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF1D0),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => _showReceiptActions(
          context,
          canEdit: canEdit,
          canDelete: canDelete,
          onView: onView,
          onEdit: onEdit,
          onDelete: onDelete,
        ),
        child: const SizedBox(
          width: 30,
          height: 30,
          child: Icon(
            Icons.more_vert_rounded,
            size: 18,
            color: AppColors.headerDeep,
          ),
        ),
      ),
    );
  }
}

class _PayModeChip extends StatelessWidget {
  const _PayModeChip({required this.payMode});

  final String payMode;

  @override
  Widget build(BuildContext context) {
    final String label;
    final Color bg;
    final Color fg;
    final Color border;
    switch (payMode) {
      case 'ચેક':
        label = 'Cheque';
        bg = const Color(0xFFE3F2FD);
        fg = const Color(0xFF1565C0);
        border = const Color(0xFF90CAF9);
      case 'UPI':
        label = 'UPI';
        bg = const Color(0xFFE8F5E9);
        fg = const Color(0xFF2E7D32);
        border = const Color(0xFFA5D6A7);
      default:
        label = 'Cash';
        bg = const Color(0xFFFFF3E0);
        fg = const Color(0xFFE65100);
        border = const Color(0xFFFFCC80);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({required this.amount});

  final num amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF8E6), Color(0xFFF8E6B0)],
        ),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x88D4A017)),
      ),
      child: Text(
        formatInr(amount),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: AppColors.headerDeep,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

class _CityChip extends StatelessWidget {
  const _CityChip({required this.city});

  final String city;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: const Color(0xFFF3E8D2),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x66B8860B)),
      ),
      child: Text(
        city.trim(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: AppColors.headerDeep,
        ),
      ),
    );
  }
}

class _ReceiptBadge extends StatelessWidget {
  const _ReceiptBadge({required this.number});

  final String number;

  @override
  Widget build(BuildContext context) {
    const borderRadius = BorderRadius.all(Radius.circular(9));

    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFD4A017),
            Color(0xFFF0D278),
            Color(0xFFB8860B),
          ],
        ),
      ),
      padding: const EdgeInsets.all(2),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: const BoxDecoration(
          color: AppColors.header,
          borderRadius: borderRadius,
        ),
        child: Text(
          number,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
