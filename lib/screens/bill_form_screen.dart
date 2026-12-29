import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/bill.dart';
import '../services/app_store.dart';
import '../theme.dart';
import '../utils/amount_words.dart';
import '../widgets/premium_sheets.dart';
import 'bill_view_screen.dart';

class BillFormScreen extends StatefulWidget {
  const BillFormScreen({super.key, this.editId});

  /// When set, loads an existing bill for update (same form as create).
  final String? editId;

  @override
  State<BillFormScreen> createState() => _BillFormScreenState();
}

class _BillFormScreenState extends State<BillFormScreen> {
  final _draftName = TextEditingController();
  final _draftQty = TextEditingController(text: '1');
  final _draftRate = TextEditingController();

  final List<BillLineItem> _addedItems = [];
  final _scrollCtrl = ScrollController();

  /// When set, top fields update this list index on save.
  int? _editingIndex;

  String? _error;
  bool _busy = false;
  String _previewDate = todayFormatted();
  String? _loadedEditBillNo;

  bool get _isEditingBill => widget.editId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadBillForEdit());
  }

  void _loadBillForEdit() {
    final id = widget.editId;
    if (id == null) return;
    final store = context.read<AppStore>();
    final bill = store.getBill(id);
    if (!mounted) return;
    if (bill == null) {
      setState(() => _error = 'Bill not found or no access.');
      return;
    }
    if (!store.canEditBill(bill)) {
      setState(() {
        _error = bill.isPaid
            ? 'This bill is paid — only view is allowed.'
            : 'You cannot edit this bill.';
      });
      return;
    }
    setState(() {
      _addedItems
        ..clear()
        ..addAll(bill.items);
      _previewDate = bill.date;
      _loadedEditBillNo = bill.billNo;
      _editingIndex = null;
      _clearDraftFields();
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _draftName.dispose();
    _draftQty.dispose();
    _draftRate.dispose();
    super.dispose();
  }

  static String _numField(double n) {
    if (n == n.truncateToDouble()) return n.toInt().toString();
    return n.toStringAsFixed(2);
  }

  void _clearDraftFields() {
    _draftName.clear();
    _draftRate.clear();
    _draftQty.text = '1';
  }

  void _cancelEdit() {
    setState(() {
      _editingIndex = null;
      _clearDraftFields();
      _error = null;
    });
  }

  void _startEdit(int index) {
    final it = _addedItems[index];
    _draftName.text = it.name;
    _draftQty.text = _numField(it.quantity);
    _draftRate.text = _numField(it.rupees);
    setState(() {
      _editingIndex = index;
      _error = null;
    });
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _bumpDraftQty(double delta) {
    var q = double.tryParse(_draftQty.text.trim()) ?? 1;
    q = (q + delta).clamp(1, 999999);
    _draftQty.text =
        q == q.truncateToDouble() ? '${q.toInt()}' : q.toStringAsFixed(2);
    setState(() {});
  }

  BillLineItem? _readDraftItem() {
    final name = _draftName.text.trim();
    final qty = double.tryParse(_draftQty.text.trim());
    final rate = double.tryParse(_draftRate.text.trim());
    if (name.isEmpty) {
      throw Exception('Enter item name.');
    }
    if (qty == null || qty <= 0) {
      throw Exception('Quantity must be greater than 0.');
    }
    if (rate == null || rate < 0) {
      throw Exception('Enter valid rate.');
    }
    return BillLineItem(name: name, quantity: qty, rupees: rate);
  }

  void _commitItemFromDraft() {
    setState(() => _error = null);
    try {
      final item = _readDraftItem();
      if (item == null) return;
      setState(() {
        final editAt = _editingIndex;
        if (editAt != null) {
          _addedItems[editAt] = item;
          _editingIndex = null;
        } else {
          _addedItems.add(item);
        }
        _clearDraftFields();
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _removeItem(int index) {
    setState(() {
      if (_editingIndex == index) {
        _editingIndex = null;
        _clearDraftFields();
      } else if (_editingIndex != null && index < _editingIndex!) {
        _editingIndex = _editingIndex! - 1;
      }
      _addedItems.removeAt(index);
    });
  }

  double get _previewTotal {
    var t = 0.0;
    for (final it in _addedItems) {
      t += it.lineTotal;
    }
    return t;
  }

  void _resetForm() {
    _editingIndex = null;
    _clearDraftFields();
    _addedItems.clear();
    _previewDate = todayFormatted();
    setState(() {});
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    final store = context.read<AppStore>();
    try {
      if (_addedItems.isEmpty) {
        throw Exception('Add at least one item with Add Item.');
      }
      final Bill bill;
      if (_isEditingBill) {
        bill = await store.updateBill(
          id: widget.editId!,
          items: List.of(_addedItems),
        );
      } else {
        bill = await store.createBill(items: List.of(_addedItems));
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => BillViewScreen(
            billId: bill.id,
            initialBill: bill,
          ),
        ),
      );
      if (!mounted) return;
      if (_isEditingBill) {
        Navigator.of(context).pop();
      } else {
        _resetForm();
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _previewTotal;

    final isEditingItem = _editingIndex != null;

    return ListView(
      controller: _scrollCtrl,
      padding: EdgeInsets.fromLTRB(AppInsets.pageH, 10, AppInsets.pageH, 20),
      children: [
        Consumer<AppStore>(
          builder: (context, store, _) {
            final no = _loadedEditBillNo ??
                padReceiptNo(store.upcomingBillNo);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.box,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Bill no.: $no',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Date: $_previewDate',
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _TotalAmountBar(total: total),
                const SizedBox(height: 10),
                Divider(
                  height: 1,
                  color: AppColors.header.withValues(alpha: 0.12),
                ),
              ],
            );
          },
        ),
        if (isEditingItem) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.box.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Editing item — change details below, then Update',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.headerDeep,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _cancelEdit,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        TextField(
          controller: _draftName,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Item Name — Decoration (Ex.)',
            filled: true,
            fillColor: Colors.white,
            suffixIcon: Icon(
              Icons.shopping_cart_outlined,
              color: AppColors.header.withValues(alpha: 0.7),
              size: 22,
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide(
                color: AppColors.header.withValues(alpha: 0.15),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide(
                color: AppColors.header.withValues(alpha: 0.15),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: AppColors.accent, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: AppColors.header.withValues(alpha: 0.15),
                  ),
                ),
                child: Row(
                  children: [
                    _QtyCircleBtn(
                      icon: Icons.remove,
                      filled: false,
                      onTap: () => _bumpDraftQty(-1),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _draftQty,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Qty',
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                    _QtyCircleBtn(
                      icon: Icons.add,
                      filled: true,
                      onTap: () => _bumpDraftQty(1),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _draftRate,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: 'Rate (₹)',
                  filled: true,
                  fillColor: Colors.white,
                  suffixIcon: Icon(
                    Icons.sell_outlined,
                    color: AppColors.header.withValues(alpha: 0.7),
                    size: 22,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(
                      color: AppColors.header.withValues(alpha: 0.15),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(
                      color: AppColors.header.withValues(alpha: 0.15),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide:
                        const BorderSide(color: AppColors.accent, width: 2),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _commitItemFromDraft,
            icon: Icon(
              isEditingItem ? Icons.check_rounded : Icons.add_rounded,
              size: 20,
            ),
            label: Text(
              isEditingItem ? 'Update Item' : 'Add Item',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.header,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: AppColors.header.withValues(alpha: 0.35),
                width: 1.5,
              ),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        if (_addedItems.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const Text(
                'Added items',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.headerDeep,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F0FE),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF90CAF9)),
                ),
                child: Text(
                  '${_addedItems.length}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1565C0),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _AddedItemsPanel(
            children: List.generate(_addedItems.length, (i) {
              final it = _addedItems[i];
              return _AddedItemCard(
                index: i + 1,
                item: it,
                isEditing: _editingIndex == i,
                showDivider: i < _addedItems.length - 1,
                onEdit: () => _startEdit(i),
                onRemove: () => _removeItem(i),
              );
            }),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3D6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: AppColors.header,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.headerDeep,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Material(
          elevation: 4,
          shadowColor: AppColors.header.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: _busy ? null : _submit,
            borderRadius: BorderRadius.circular(16),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  colors: [AppColors.headerDeep, AppColors.header],
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: _busy
                        ? const Padding(
                            padding: EdgeInsets.all(8),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.header,
                            ),
                          )
                        : const Icon(
                            Icons.check_rounded,
                            color: AppColors.header,
                            size: 22,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _busy
                          ? 'Saving...'
                          : (_isEditingBill ? 'Save Bill' : 'Create Bill'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TotalAmountBar extends StatelessWidget {
  const _TotalAmountBar({required this.total});

  final double total;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF9E8E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x33B85454)),
      ),
      alignment: Alignment.center,
      child: Row(
        children: [
          const Icon(
            Icons.payments_outlined,
            color: AppColors.header,
            size: 17,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Total Amount',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.headerDeep,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.header,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              formatInr(total),
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QtyCircleBtn extends StatelessWidget {
  const _QtyCircleBtn({
    required this.icon,
    required this.onTap,
    this.filled = true,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? AppColors.header : const Color(0xFFE8E0D8),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(
            icon,
            size: 15,
            color: filled ? Colors.white : AppColors.header,
          ),
        ),
      ),
    );
  }
}

class _AddedItemsPanel extends StatelessWidget {
  const _AddedItemsPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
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
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _AddedItemCard extends StatelessWidget {
  const _AddedItemCard({
    required this.index,
    required this.item,
    required this.onEdit,
    required this.onRemove,
    this.isEditing = false,
    this.showDivider = true,
  });

  final int index;
  final BillLineItem item;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final bool isEditing;
  final bool showDivider;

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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: isEditing
                ? AppColors.box.withValues(alpha: 0.45)
                : Colors.white,
            border: isEditing
                ? const Border(
                    left: BorderSide(color: AppColors.accent, width: 3),
                  )
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 11, 8, 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.header.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.header.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Text(
                    '$index',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.headerDeep,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1A2A40),
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _AddedItemQtyChip(
                            qtyLabel: _qtyLabel(item.quantity),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 5),
                            child: Text(
                              '×',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                          _AddedItemRateChip(
                            rateLabel: _rateLabel(item.rupees),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _AddedItemLineTotal(amount: item.lineTotal),
                const SizedBox(width: 4),
                _AddedItemLineMenu(
                  itemName: item.name,
                  onEdit: onEdit,
                  onRemove: onRemove,
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          const Divider(
            height: 1,
            thickness: 1,
            color: Color(0x33D4A017),
          ),
      ],
    );
  }
}

class _AddedItemQtyChip extends StatelessWidget {
  const _AddedItemQtyChip({required this.qtyLabel});

  final String qtyLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F0FE),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF90CAF9)),
      ),
      child: Text(
        'Qty ${qtyLabel}x',
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: Color(0xFF1565C0),
        ),
      ),
    );
  }
}

class _AddedItemRateChip extends StatelessWidget {
  const _AddedItemRateChip({required this.rateLabel});

  final String rateLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFCC80)),
      ),
      child: Text(
        '₹ $rateLabel',
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: Color(0xFFE65100),
        ),
      ),
    );
  }
}

class _AddedItemLineTotal extends StatelessWidget {
  const _AddedItemLineTotal({required this.amount});

  final double amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 72, maxWidth: 108),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.header,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x337B1717),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Total',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Color(0xCCFFF1D0),
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formatInr(amount),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFFFFF1D0),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddedItemLineMenu extends StatelessWidget {
  const _AddedItemLineMenu({
    required this.itemName,
    required this.onEdit,
    required this.onRemove,
  });

  final String itemName;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF1D0),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => _showAddedItemActions(
          context,
          itemName: itemName,
          onEdit: onEdit,
          onRemove: onRemove,
        ),
        child: const SizedBox(
          width: 32,
          height: 32,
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

Future<void> _showAddedItemActions(
  BuildContext context, {
  required String itemName,
  required VoidCallback onEdit,
  required VoidCallback onRemove,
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
            padding: EdgeInsets.fromLTRB(AppInsets.pageH, 10, AppInsets.pageH, 18),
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
                  'Item options',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.headerDeep,
                  ),
                ),
                const SizedBox(height: 12),
                _AddedItemActionTile(
                  icon: Icons.edit_outlined,
                  label: 'Edit item',
                  color: const Color(0xFF1565C0),
                  onTap: () => Navigator.pop(ctx, 'edit'),
                ),
                const SizedBox(height: 8),
                _AddedItemActionTile(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete item',
                  color: const Color(0xFFB71C1C),
                  onTap: () => Navigator.pop(ctx, 'delete'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  if (action == 'edit') {
    onEdit();
    return;
  }
  if (action == 'delete') {
    if (!context.mounted) return;
    final label = itemName.trim().isEmpty ? 'this item' : itemName.trim();
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Delete item?',
      message: 'Remove "$label" from the bill?',
      confirmLabel: 'Delete',
      icon: Icons.delete_outline_rounded,
      destructive: true,
    );
    if (ok == true) onRemove();
  }
}

class _AddedItemActionTile extends StatelessWidget {
  const _AddedItemActionTile({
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