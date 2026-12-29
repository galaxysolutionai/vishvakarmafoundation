import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:signature/signature.dart';

import '../services/app_store.dart';
import '../theme.dart';

class SignatureScreen extends StatefulWidget {
  const SignatureScreen({super.key});

  @override
  State<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<SignatureScreen> {
  late final SignatureController _controller;
  String? _message;
  bool _ok = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _controller = SignatureController(
      penStrokeWidth: 3,
      penColor: Colors.black87,
      exportBackgroundColor: Colors.white,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_controller.isEmpty) {
      setState(() {
        _message = 'Please sign on the pad first.';
        _ok = false;
      });
      return;
    }
    final store = context.read<AppStore>();
    setState(() => _busy = true);
    try {
      final bytes = await _controller.toPngBytes();
      if (bytes == null) throw Exception('Failed to save signature.');
      await store.saveMySignature(base64Encode(bytes));
      if (!mounted) return;
      final no = store.mySignatureNo;
      setState(() {
        _message = no != null && no > 0
            ? 'Signature saved as Sig #$no (${store.currentUser?.email}).'
            : 'Signature saved (${store.currentUser?.email}).';
        _ok = true;
      });
      _controller.clear();
    } catch (e) {
      setState(() {
        _message = e.toString().replaceFirst('Exception: ', '');
        _ok = false;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearSaved() async {
    final store = context.read<AppStore>();
    setState(() => _busy = true);
    try {
      await store.clearMySignature();
      _controller.clear();
      if (!mounted) return;
      setState(() {
        _message = 'Saved signature removed.';
        _ok = true;
      });
    } catch (e) {
      setState(() {
        _message = e.toString().replaceFirst('Exception: ', '');
        _ok = false;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final email = store.currentUser?.email ?? '';
    final mine = store.mySignature;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppInsets.pageH,
        16,
        AppInsets.pageH,
        16,
      ),
      children: [
        Text(
          store.currentUser?.isAdmin == true
              ? 'Admin signature (once)'
              : 'My signature (once)',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.headerDeep,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          store.currentUser?.isAdmin == true
              ? 'Email: $email\nSave once. Admin signature is required for receipts. Staff without their own signature will use this admin signature on the slip.'
              : 'Email: $email\nOptional. If you save one, your receipts use it. If not, the admin signature is used automatically.',
          style: const TextStyle(
              color: AppColors.muted, fontSize: 13, height: 1.35),
        ),
        const SizedBox(height: 14),
        if (mine != null && mine.isNotEmpty) ...[
          Text(
            store.mySignatureNo != null && store.mySignatureNo! > 0
                ? 'Saved signature · Sig #${store.mySignatureNo}'
                : 'Saved signature:',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Container(
            height: 80,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.header),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Image.memory(
              base64Decode(mine),
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 14),
        ],
        const Text('New signature (draw):',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Container(
          height: 220,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppColors.header, width: 2),
            borderRadius: BorderRadius.circular(10),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Signature(
              controller: _controller,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _message!,
              style: TextStyle(color: _ok ? Colors.green.shade800 : Colors.red),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving...' : 'Save signature'),
            ),
            FilledButton.tonal(
              onPressed: _busy ? null : () => setState(_controller.clear),
              child: const Text('Clear pad'),
            ),
            TextButton(
              onPressed: _busy ? null : _clearSaved,
              child: const Text('Remove saved'),
            ),
          ],
        ),
      ],
    );
  }
}
