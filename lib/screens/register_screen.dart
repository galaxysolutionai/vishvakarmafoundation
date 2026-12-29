import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_store.dart';
import '../theme.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String _role = 'staff';
  String? _error;
  String? _success;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _success = null;
      _busy = true;
    });
    try {
      if (_name.text.trim().isEmpty) {
        throw Exception('Please enter your name.');
      }
      if (_password.text.length < 6) {
        throw Exception('Password must be at least 6 characters.');
      }
      if (_password.text != _confirm.text) {
        throw Exception('Passwords do not match.');
      }
      final store = context.read<AppStore>();
      final roleToUse = store.hasAdmin ? _role : 'admin';
      final msg = await store.registerUser(
        email: _email.text,
        password: _password.text,
        role: roleToUse,
        displayName: _name.text,
      );
      if (!mounted) return;

      _name.clear();
      _email.clear();
      _password.clear();
      _confirm.clear();
      setState(() {
        _role = 'staff';
        _success = null;
        _error = null;
        _busy = false;
      });

      final loggedIn = store.isLoggedIn;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 4),
        ),
      );

      if (loggedIn) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasAdmin = context.watch<AppStore>().hasAdmin;

    return Scaffold(
      appBar: AppBar(title: const Text('Register')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: AppInsets.pageHMedium,
              vertical: 20,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                color: AppColors.paper,
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppColors.header, width: 1.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Register — choose role',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.headerDeep,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SegmentedButton<String>(
                        segments: [
                          ButtonSegment(
                            value: 'staff',
                            label: const Text('Staff'),
                            icon: const Icon(Icons.badge_outlined),
                            enabled: hasAdmin,
                          ),
                          ButtonSegment(
                            value: 'admin',
                            label: Text(hasAdmin ? 'Admin*' : 'Admin'),
                            icon: const Icon(
                                Icons.admin_panel_settings_outlined),
                          ),
                        ],
                        selected: {hasAdmin ? _role : 'admin'},
                        onSelectionChanged: (s) {
                          if (!hasAdmin && s.first == 'staff') return;
                          setState(() => _role = s.first);
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        hasAdmin
                            ? (_role == 'staff'
                                ? 'After staff registers, login works only when admin approves.'
                                : 'An admin already exists — new admin requests also need approval.')
                            : 'No admin yet. Register as Admin first. Staff cannot register until an admin exists.',
                        style: TextStyle(
                          fontSize: 12,
                          color: hasAdmin
                              ? AppColors.muted
                              : Colors.red.shade800,
                          fontWeight:
                              hasAdmin ? FontWeight.w500 : FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: _role == 'admin'
                              ? 'Name *'
                              : 'Staff name *',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration:
                            const InputDecoration(labelText: 'Email'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        decoration:
                            const InputDecoration(labelText: 'Password'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _confirm,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Confirm password',
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(_error!,
                            style: const TextStyle(color: Colors.red)),
                      ],
                      if (_success != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _success!,
                          style: TextStyle(color: Colors.green.shade800),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(_busy ? 'Please wait...' : 'Register'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Back to login'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
