import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/bill.dart';
import '../services/app_store.dart';
import '../theme.dart';
import '../utils/amount_words.dart';
import '../widgets/premium_sheets.dart';
import 'bill_form_screen.dart';
import 'bill_view_screen.dart';

class BillListScreen extends StatefulWidget {
  const BillListScreen({super.key});

  @override
  State<BillListScreen> createState() => _BillListScreenState();
}

class _BillListScreenState extends State<BillListScreen> {
  static const _pageSize = 10;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';
  int _visibleCount = _pageSize;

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

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  void _loadMore() {
    final store = context.read<AppStore>();
    final total = _filter(store.bills).length;
    if (_visibleCount >= total) return;
    setState(() {
      _visibleCount = (_visibleCount + _pageSize).clamp(0, total);
    });
  }

  List<Bill> _filter(List<Bill> bills) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return bills;
    return bills.where((b) {
      if (b.billNo.toLowerCase().contains(q)) return true;
      if (b.date.toLowerCase().contains(q)) return true;
      if (b.creatorLabel.toLowerCase().contains(q)) return true;
      for (final it in b.items) {
        if (it.name.toLowerCase().contains(q)) return true;
      }
      return false;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final all = store.bills;
    final bills = _filter(all);
    final visibleCount = _visibleCount.clamp(0, bills.length);
    final visibleBills = bills.take(visibleCount).toList(growable: false);
    final hasMore = visibleCount < bills.length;
    final totalCount = bills.length;
    final totalAmount = bills.fold<double>(0, (s, b) => s + b.total);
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
          child: TextField(
            controller: _search,
            onChanged: (v) => setState(() {
              _query = v;
              _visibleCount = _pageSize;
            }),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search bill no., item, date…',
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
                          _visibleCount = _pageSize;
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
                  '$totalCount bill${totalCount == 1 ? '' : 's'}',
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
          child: !store.billsReady
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text(
                        'Loading bills…',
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
                      'No bills yet.\nCreate one from New → Bill.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 16),
                    ),
                  ),
                )
              : bills.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching bills found.',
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
                      itemCount: visibleBills.length + (hasMore ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        if (i >= visibleBills.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                              child: Column(
                                children: [
                                  SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Loading more bills…',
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
                        final b = visibleBills[i];
                        return _PremiumBillCard(
                          bill: b,
                          canEdit: store.canEditBill(b),
                          canDelete: store.canDeleteBill(b),
                          onView: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => BillViewScreen(billId: b.id),
                              ),
                            );
                          },
                          onEdit: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    title: Text('Edit Bill ${b.billNo}'),
                                  ),
                                  body: BillFormScreen(editId: b.id),
                                ),
                              ),
                            );
                          },
                          onDelete: () => _confirmDeleteBill(context, store, b),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Future<void> _confirmDeleteBill(
    BuildContext context,
    AppStore store,
    Bill b,
  ) async {
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Delete bill?',
      message:
          'Delete bill ${b.billNo} (${formatInr(b.total)})?\nThis cannot be undone.',
      confirmLabel: 'Delete',
      icon: Icons.delete_outline_rounded,
      destructive: true,
    );
    if (ok != true || !context.mounted) return;
    try {
      await store.deleteBill(b.id);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }
}

class _PremiumBillCard extends StatelessWidget {
  const _PremiumBillCard({
    required this.bill,
    required this.canEdit,
    required this.canDelete,
    required this.onView,
    required this.onEdit,
    required this.onDelete,
  });

  final Bill bill;
  final bool canEdit;
  final bool canDelete;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String get _itemSummary {
    if (bill.items.isEmpty) return '—';
    if (bill.items.length == 1) return bill.items.first.name;
    return '${bill.items.first.name} +${bill.items.length - 1} more';
  }

  @override
  Widget build(BuildContext context) {
    final b = bill;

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
            padding: const EdgeInsets.fromLTRB(10, 6, 6, 4),
            child: Builder(
              builder: (context) {
                final itemCount = b.items.length;
                final itemsLabel = itemCount == 0
                    ? 'No items'
                    : itemCount == 1
                        ? '1 item'
                        : '$itemCount items';

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _BillBadge(number: b.billNo),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _BillCardTitle(text: _itemSummary),
                        ),
                        const SizedBox(width: 6),
                        _BillAmountChip(amount: b.total),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _BillPaymentStatusChip(isPaid: b.isPaid),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.inventory_2_outlined,
                          size: 13,
                          color: AppColors.header,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            itemsLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.1,
                              color: Color(0xFF2A3340),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _BillOverflowMenu(
                          canEdit: canEdit,
                          canDelete: canDelete,
                          onView: onView,
                          onEdit: onEdit,
                          onDelete: onDelete,
                        ),
                      ],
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
                            b.creatorLabel,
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
                          b.date,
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

class _BillCardTitle extends StatelessWidget {
  const _BillCardTitle({required this.text});

  final String text;

  static const _style = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: Color(0xFF1A2A40),
    height: 1.15,
  );

  @override
  Widget build(BuildContext context) {
    final display = text.isEmpty ? '—' : text;

    return Text(
      display,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.start,
      style: _style,
    );
  }
}

class _BillPaymentStatusChip extends StatelessWidget {
  const _BillPaymentStatusChip({required this.isPaid});

  final bool isPaid;

  @override
  Widget build(BuildContext context) {
    final bg = isPaid ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0);
    final fg = isPaid ? const Color(0xFF2E7D32) : const Color(0xFFE65100);
    final border = isPaid ? const Color(0xFFA5D6A7) : const Color(0xFFFFCC80);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Text(
        isPaid ? 'Paid' : 'Unpaid',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }
}

class _BillBadge extends StatelessWidget {
  const _BillBadge({required this.number});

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

class _BillAmountChip extends StatelessWidget {
  const _BillAmountChip({required this.amount});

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

class _BillOverflowMenu extends StatelessWidget {
  const _BillOverflowMenu({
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
        onTap: () => _showBillActions(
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

Future<void> _showBillActions(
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
                  'Bill options',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.headerDeep,
                  ),
                ),
                const SizedBox(height: 12),
                _BillActionTile(
                  icon: Icons.visibility_outlined,
                  label: 'View',
                  color: AppColors.headerDeep,
                  onTap: () => Navigator.pop(ctx, 'view'),
                ),
                if (canEdit) ...[
                  const SizedBox(height: 8),
                  _BillActionTile(
                    icon: Icons.edit_outlined,
                    label: 'Edit',
                    color: const Color(0xFF1565C0),
                    onTap: () => Navigator.pop(ctx, 'edit'),
                  ),
                ],
                if (canDelete) ...[
                  const SizedBox(height: 8),
                  _BillActionTile(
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

class _BillActionTile extends StatelessWidget {
  const _BillActionTile({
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