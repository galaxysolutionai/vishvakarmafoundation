import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_store.dart';
import '../theme.dart';
import '../utils/amount_words.dart';
import '../utils/whatsapp.dart';
import 'receipt_view_screen.dart';

class ReceiptFormScreen extends StatefulWidget {
  const ReceiptFormScreen({super.key, this.editId});

  final String? editId;

  @override
  State<ReceiptFormScreen> createState() => _ReceiptFormScreenState();
}

class _ReceiptFormScreenState extends State<ReceiptFormScreen> {
  final _name = TextEditingController();
  final _village = TextEditingController();
  final _amount = TextEditingController();
  final _cheque = TextEditingController();
  final _whatsapp = TextEditingController();
  /// Stored in Gujarati for the slip image.
  String _payMode = 'રોકડા';
  String? _error;
  bool _busy = false;
  String _previewNo = '0001';
  String _previewDate = todayFormatted();

  bool get isEdit => widget.editId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _load() {
    final store = context.read<AppStore>();
    if (isEdit) {
      final r = store.getReceipt(widget.editId!);
      if (r != null) {
        _name.text = r.name;
        _village.text = r.village;
        _amount.text = r.amount.toStringAsFixed(
          r.amount.truncateToDouble() == r.amount ? 0 : 2,
        );
        _cheque.text = r.cheque;
        _whatsapp.text = r.whatsapp;
        _payMode = r.payMode;
        _previewNo = r.receiptNo;
        _previewDate = r.date;
      }
    } else {
      _previewNo = padReceiptNo(store.upcomingReceiptNo);
      _previewDate = todayFormatted();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _name.dispose();
    _village.dispose();
    _amount.dispose();
    _cheque.dispose();
    _whatsapp.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    final store = context.read<AppStore>();
    try {
      final name = _name.text.trim();
      final amount = double.tryParse(_amount.text.trim());
      final wa = _whatsapp.text.trim();
      if (name.isEmpty) throw Exception('Please enter the name.');
      if (amount == null || amount <= 0) {
        throw Exception('Please enter a valid amount.');
      }
      if (_payMode == 'રોકડા' && amount > 9999) {
        throw Exception(
          'Cash receipt max amount is ₹9,999. Use Cheque / UPI for higher amount.',
        );
      }
      if (wa.isNotEmpty && !looksLikeWhatsappPhone(wa)) {
        throw Exception('Please enter a valid WhatsApp number (10 digits).');
      }

      final receipt = isEdit
          ? await store.updateReceipt(
              id: widget.editId!,
              name: name,
              village: _village.text,
              amount: amount,
              payMode: _payMode,
              cheque: _cheque.text,
              whatsapp: wa,
            )
          : await store.createReceipt(
              name: name,
              village: _village.text,
              amount: amount,
              payMode: _payMode,
              cheque: _cheque.text,
              whatsapp: wa,
            );

      if (!mounted) return;
      if (!isEdit) {
        _name.clear();
        _village.clear();
        _amount.clear();
        _cheque.clear();
        _whatsapp.clear();
        _payMode = 'રોકડા';
        _previewNo = padReceiptNo(store.upcomingReceiptNo);
        _previewDate = todayFormatted();
      }

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReceiptViewScreen(receiptId: receipt.id),
        ),
      );
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          isEdit ? 'Edit receipt' : 'New receipt form',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.headerDeep,
          ),
        ),
        const SizedBox(height: 12),
        Consumer<AppStore>(
          builder: (context, store, _) {
            final no = isEdit
                ? _previewNo
                : padReceiptNo(store.upcomingReceiptNo);
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.box,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Receipt no.: $no',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Expanded(child: Text('Date: $_previewDate')),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Name *'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _village,
          decoration: const InputDecoration(labelText: 'Village / City'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Amount (₹) *'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _whatsapp,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'WhatsApp number',
            hintText: '9876543210',
            helperText: 'If filled, share goes to this number',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          // ignore: deprecated_member_use
          value: _payMode,
          decoration: const InputDecoration(labelText: 'Payment'),
          items: const [
            DropdownMenuItem(value: 'રોકડા', child: Text('Cash')),
            DropdownMenuItem(value: 'ચેક', child: Text('Cheque')),
            DropdownMenuItem(value: 'UPI', child: Text('UPI / Online')),
          ],
          onChanged: (v) => setState(() => _payMode = v ?? 'રોકડા'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cheque,
          decoration: const InputDecoration(labelText: 'Cheque / Ref no.'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
        const SizedBox(height: 12),
        Builder(
          builder: (context) {
            final store = context.watch<AppStore>();
            final hasOwn = store.mySignature != null;
            final hasAdmin = store.adminSignature != null;
            final isAdmin = store.currentUser?.isAdmin == true;
            final ready = hasOwn || (!isAdmin && hasAdmin);
            final pick = store.resolveSignatureForSave();
            String hint;
            if (isEdit) {
              final r = store.getReceipt(widget.editId!);
              hint = r != null && r.signatureNo > 0
                  ? 'Locked signature: Sig #${r.signatureNo} (same as when created).'
                  : 'Edit keeps the original signature on the slip.';
            } else if (hasOwn && pick != null && pick.sigNo > 0) {
              hint =
                  'Signature: Sig #${pick.sigNo} will be saved on this receipt.';
            } else if (hasOwn) {
              hint =
                  'Signature: your saved signature will be used (number assigning…).';
            } else if (isAdmin) {
              hint =
                  'No signature yet — open the Sign tab and save once before creating receipts.';
            } else if (hasAdmin && pick != null && pick.sigNo > 0) {
              hint =
                  'Admin Sig #${pick.sigNo} will be saved on this receipt.';
            } else if (hasAdmin) {
              hint =
                  'You have no personal signature — admin signature will be used on the slip.';
            } else {
              hint =
                  'No signature available. Ask admin to save a signature first.';
            }
            return Text(
              hint,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: ready ? AppColors.muted : Colors.red.shade800,
                fontWeight: FontWeight.w600,
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Saving...' : 'Save / Next →'),
        ),
      ],
    );

    if (isEdit) {
      return Scaffold(
        appBar: AppBar(title: Text('Edit $_previewNo')),
        body: form,
      );
    }
    return form;
  }
}
