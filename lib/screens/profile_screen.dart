import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/app_store.dart';
import '../theme.dart';
import '../widgets/premium_sheets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? _message;
  bool _ok = true;
  bool _busy = false;

  Future<void> _editName() async {
    final store = context.read<AppStore>();
    final current = store.currentUser?.displayName.trim().isNotEmpty == true
        ? store.currentUser!.displayName.trim()
        : (store.currentUser?.labelName ?? '');
    final next = await showPremiumInputSheet(
      context,
      title: 'Edit name',
      message: 'Update the name shown on your profile.',
      label: 'Name',
      hint: 'Your full name',
      initialValue: current,
      keyboardType: TextInputType.name,
      cancelLabel: 'Close',
      secondaryLabel: 'Clear',
      confirmLabel: 'Save',
      icon: Icons.badge_outlined,
    );
    if (next == null || !mounted) return;
    final name = next.trim();
    if (name.isEmpty) {
      setState(() {
        _message = 'Please enter your name.';
        _ok = false;
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await store.updateMyDisplayName(name);
      if (!mounted) return;
      setState(() {
        _message = 'Name updated.';
        _ok = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _message = e.toString().replaceFirst('Exception: ', '');
        _ok = false;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final store = context.read<AppStore>();
    final email = store.currentUser?.email ?? '';
    final confirm = await showPremiumConfirmSheet(
      context,
      title: 'Reset password?',
      message: 'A password reset link will be sent to:\n$email',
      confirmLabel: 'Send link',
      icon: Icons.lock_reset_rounded,
    );
    if (confirm != true || !mounted) return;

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await store.sendMyPasswordResetEmail();
      if (!mounted) return;
      setState(() {
        _message = 'Reset link sent to $email. Check your inbox.';
        _ok = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _message = e.toString().replaceFirst('Exception: ', '');
        _ok = false;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    final store = context.read<AppStore>();
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Logout?',
      message: 'Are you sure you want to logout from this account?',
      cancelLabel: 'Stay',
      confirmLabel: 'Logout',
      icon: Icons.logout_rounded,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    // Pop profile first, then logout so RootGate can show Login.
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    await store.logout();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final user = store.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text('Not logged in.')));
    }

    final perms = <String>[
      if (store.canCreate) 'Create',
      if (store.canEdit) 'Edit',
      if (store.canDelete) 'Delete',
      if (store.canSign) 'Sign',
    ];
    final initial = user.labelName.isNotEmpty
        ? user.labelName.characters.first.toUpperCase()
        : '?';

    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        systemNavigationBarColor: Color(0xFFF7ECD4),
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarDividerColor: Color(0xFFF7ECD4),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF7ECD4),
        appBar: AppBar(
          title: const Text('My profile'),
          elevation: 0,
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            AppInsets.pageH,
            14,
            AppInsets.pageH,
            24 + bottomInset,
          ),
          children: [
          // —— Hero profile card ——
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x337B1717),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(
                      AppInsets.pageHMedium,
                      28,
                      AppInsets.pageHMedium,
                      22,
                    ),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFFFFF8EA),
                          Color(0xFFF3E0B8),
                        ],
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFFF0D278),
                                Color(0xFFD4A017),
                                Color(0xFFB8860B),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.accent.withValues(alpha: 0.45),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: 40,
                            backgroundColor: AppColors.header,
                            child: Text(
                              initial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          user.labelName,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.headerDeep,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFFF8E6B0),
                                Color(0xFFE8C45A),
                              ],
                            ),
                            border: Border.all(
                              color: const Color(0xFFD4A017),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                user.isAdmin
                                    ? Icons.admin_panel_settings_rounded
                                    : Icons.badge_rounded,
                                size: 16,
                                color: AppColors.header,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                user.isAdmin ? 'Admin' : 'Staff',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.headerDeep,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Soft mandala-like rings
                  Positioned(
                    left: -30,
                    top: -20,
                    child: CustomPaint(
                      size: const Size(120, 120),
                      painter: _MandalaPainter(
                        color: AppColors.accent.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                  Positioned(
                    right: -24,
                    bottom: 10,
                    child: CustomPaint(
                      size: const Size(100, 100),
                      painter: _MandalaPainter(
                        color: AppColors.header.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  // Gold wave footer
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: CustomPaint(
                      size: const Size(double.infinity, 14),
                      painter: _GoldWavePainter(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // —— Account card ——
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8EA),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0x55D4A017)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1A7B1717),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 22, 10),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.headerDeep, AppColors.header],
                      ),
                      borderRadius: BorderRadius.only(
                        bottomRight: Radius.circular(22),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person_rounded,
                            color: Colors.white, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Account',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Column(
                    children: [
                      _AccountRow(
                        icon: Icons.person_outline_rounded,
                        label: 'Name',
                        value: user.labelName,
                        onEdit: _busy ? null : _editName,
                      ),
                      const _Hairline(),
                      _AccountRow(
                        icon: Icons.mail_outline_rounded,
                        label: 'Email',
                        value: user.email,
                      ),
                      const _Hairline(),
                      _AccountRow(
                        icon: Icons.verified_user_outlined,
                        label: 'Role',
                        value: user.isAdmin ? 'Admin' : 'Staff',
                      ),
                      const _Hairline(),
                      _AccountRow(
                        icon: Icons.tune_rounded,
                        label: 'Permissions',
                        value: user.isAdmin
                            ? 'Full access'
                            : (perms.isEmpty ? 'None' : perms.join(', ')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (_message != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _ok ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _message!,
                style: TextStyle(
                  color: _ok ? Colors.green.shade900 : Colors.red.shade800,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),

          // —— Reset password ——
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _busy ? null : _resetPassword,
              borderRadius: BorderRadius.circular(28),
              child: Ink(
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: const LinearGradient(
                    colors: [AppColors.headerDeep, AppColors.header],
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x447B1717),
                      blurRadius: 12,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    children: [
                      const Icon(Icons.lock_reset_rounded, color: Colors.white),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _busy ? 'Sending…' : 'Reset my password',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded,
                          color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // —— Logout ——
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _busy ? null : _logout,
              borderRadius: BorderRadius.circular(28),
              child: Ink(
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8EA),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: AppColors.header, width: 1.4),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    children: [
                      Icon(Icons.logout_rounded, color: AppColors.header),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Logout',
                          style: TextStyle(
                            color: AppColors.header,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          color: AppColors.header),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: 8 + bottomInset),
        ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onEdit,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFF8E6B0),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0x88D4A017)),
            ),
            child: Icon(icon, size: 18, color: AppColors.header),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 78,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.headerDeep,
              ),
            ),
          ),
          if (onEdit != null) ...[
            const SizedBox(width: 6),
            Icon(
              Icons.edit_rounded,
              size: 18,
              color: AppColors.header.withValues(alpha: 0.85),
            ),
          ],
        ],
      ),
    );

    if (onEdit == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(10),
        child: row,
      ),
    );
  }
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      color: const Color(0x33D4A017),
    );
  }
}

class _MandalaPainter extends CustomPainter {
  _MandalaPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(center, size.shortestSide * 0.12 * i, paint);
    }
    for (var a = 0; a < 12; a++) {
      final rad = a * math.pi / 6;
      final r = size.shortestSide * 0.48;
      canvas.drawLine(
        center,
        center + Offset(math.cos(rad) * r, math.sin(rad) * r),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MandalaPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _GoldWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFD4A017), Color(0xFFF0D278), Color(0xFFB8860B)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, 6)
      ..quadraticBezierTo(size.width * 0.25, 0, size.width * 0.5, 6)
      ..quadraticBezierTo(size.width * 0.75, 12, size.width, 4)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
