import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_user.dart';
import '../services/app_store.dart';
import '../theme.dart';
import '../utils/amount_words.dart';
import '../widgets/premium_sheets.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _userEmail = TextEditingController();
  final _userPassword = TextEditingController();
  bool _permCreate = true;
  bool _permEdit = false;
  bool _permDelete = false;
  bool _permSign = false;
  String? _message;
  bool _ok = true;

  @override
  void dispose() {
    _userEmail.dispose();
    _userPassword.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool ok = true}) {
    setState(() {
      _message = msg;
      _ok = ok;
    });
  }

  Future<void> _addUser() async {
    final store = context.read<AppStore>();
    try {
      await store.addStaff(
        email: _userEmail.text,
        password: _userPassword.text,
        permissions: UserPermissions(
          create: _permCreate,
          edit: _permEdit,
          delete: _permDelete,
          sign: _permSign,
        ),
      );
      _userEmail.clear();
      _userPassword.clear();
      setState(() {
        _permCreate = true;
        _permEdit = false;
        _permDelete = false;
        _permSign = false;
      });
      _toast('User added (approved).');
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), ok: false);
    }
  }

  Future<void> _approve(AppUser user, {required String asRole}) async {
    final store = context.read<AppStore>();
    try {
      await store.approveUser(user.id, role: asRole);
      if (!mounted) return;
      _toast(
        '${user.email} approved '
        '(${asRole == 'admin' ? 'Admin' : 'Staff'}).',
      );
    } catch (e) {
      if (!mounted) return;
      _toast(e.toString().replaceFirst('Exception: ', ''), ok: false);
    }
  }

  Future<void> _reject(AppUser user) async {
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Reject?',
      message: '${user.email}\n\nReject this registration?',
      confirmLabel: 'Reject',
      icon: Icons.person_off_rounded,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    final store = context.read<AppStore>();
    try {
      await store.rejectUser(user.id);
      if (!mounted) return;
      _toast('${user.email} rejected.');
    } catch (e) {
      if (!mounted) return;
      _toast(e.toString().replaceFirst('Exception: ', ''), ok: false);
    }
  }

  Future<void> _setRole(AppUser user, String role) async {
    if (role == user.role) return;

    final fromLabel = user.isAdmin ? 'Admin' : 'Staff';
    final toLabel = role == 'admin' ? 'Admin' : 'Staff';
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Change role?',
      message:
          'Are you sure you want to convert ${user.labelName} from $fromLabel to $toLabel?\n\n${user.email}',
      cancelLabel: 'No',
      confirmLabel: 'Yes, convert',
      icon: Icons.swap_horiz_rounded,
      destructive: role == 'staff' && user.isAdmin,
    );
    if (ok != true || !mounted) return;

    final store = context.read<AppStore>();
    try {
      await store.setUserRole(user.id, role);
      if (!mounted) return;
      _toast('${user.labelName} is now $toLabel.');
    } catch (e) {
      if (!mounted) return;
      _toast(e.toString().replaceFirst('Exception: ', ''), ok: false);
    }
  }

  Future<void> _changePassword(AppUser user) async {
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Reset password?',
      message:
          '${user.labelName}\n${user.email}\n\nA password reset link will be sent to this email.',
      confirmLabel: 'Send link',
      icon: Icons.lock_reset_rounded,
    );
    if (ok != true || !mounted) return;
    final store = context.read<AppStore>();
    try {
      await store.sendPasswordResetEmailForUser(user.id);
      if (!mounted) return;
      _toast('Reset link sent to ${user.email}.');
    } catch (e) {
      if (!mounted) return;
      _toast(e.toString().replaceFirst('Exception: ', ''), ok: false);
    }
  }

  Future<void> _deleteUser(AppUser user) async {
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Delete staff account?',
      message:
          'Delete ${user.labelName}?\n${user.email}\n\nThey will not be able to log in again.',
      confirmLabel: 'Delete',
      icon: Icons.person_remove_rounded,
      destructive: true,
    );
    if (ok != true || !mounted) return;
    final store = context.read<AppStore>();
    try {
      await store.deleteUserAccount(user.id);
      if (!mounted) return;
      _toast('${user.labelName} deleted.');
    } catch (e) {
      if (!mounted) return;
      _toast(e.toString().replaceFirst('Exception: ', ''), ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final pending = store.pendingUsers;
    final me = store.currentUser!;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppInsets.pageH,
        12,
        AppInsets.pageH,
        24,
      ),
      children: [
        if (_message != null)
          _BannerMessage(message: _message!, ok: _ok),

        Row(
          children: [
            Expanded(
              child: _StatChip(
                label: 'Next no.',
                value: padReceiptNo(store.upcomingReceiptNo),
                icon: Icons.tag_rounded,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatChip(
                label: 'Receipts',
                value: '${store.receipts.length}',
                icon: Icons.receipt_long_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        _SectionCard(
          title: 'Pending approval',
          subtitle: pending.isEmpty
              ? 'No new requests'
              : '${pending.length} waiting',
          icon: Icons.hourglass_top_rounded,
          child: pending.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'All clear — no pending registrations.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                )
              : Column(
                  children: [
                    for (final u in pending) ...[
                      _PendingUserTile(
                        user: u,
                        onApprove: () => _approve(
                          u,
                          asRole: u.isAdmin ? 'admin' : 'staff',
                        ),
                        onReject: () => _reject(u),
                      ),
                      if (u != pending.last) const SizedBox(height: 10),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 12),

        _SectionCard(
          title: 'Add user',
          subtitle: 'Directly approved staff / admin',
          icon: Icons.person_add_alt_1_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _userEmail,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  isDense: true,
                  prefixIcon: Icon(Icons.email_outlined, size: 20),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _userPassword,
                decoration: const InputDecoration(
                  labelText: 'Temporary password',
                  isDense: true,
                  prefixIcon: Icon(Icons.lock_outline_rounded, size: 20),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Permissions',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headerDeep,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _PermChip(
                    label: 'Create',
                    selected: _permCreate,
                    onTap: () => setState(() => _permCreate = !_permCreate),
                  ),
                  _PermChip(
                    label: 'Edit',
                    selected: _permEdit,
                    onTap: () => setState(() => _permEdit = !_permEdit),
                  ),
                  _PermChip(
                    label: 'Delete',
                    selected: _permDelete,
                    onTap: () => setState(() => _permDelete = !_permDelete),
                  ),
                  _PermChip(
                    label: 'Sign',
                    selected: _permSign,
                    onTap: () => setState(() => _permSign = !_permSign),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _addUser,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add user'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        _SectionCard(
          title: 'Users',
          subtitle: 'Role & permissions',
          icon: Icons.groups_rounded,
          child: Column(
            children: [
              for (var i = 0; i < store.approvedUsers.length; i++) ...[
                _UserManageTile(
                  user: store.approvedUsers[i],
                  isMe: store.approvedUsers[i].id == me.id,
                  onReset: () => _changePassword(store.approvedUsers[i]),
                  onSetRole: (role) =>
                      _setRole(store.approvedUsers[i], role),
                  onUpdatePerm: (perms) => store.updatePermissions(
                    store.approvedUsers[i].id,
                    perms,
                  ),
                  onDelete: store.approvedUsers[i].id == me.id ||
                          store.approvedUsers[i].isAdmin
                      ? null
                      : () => _deleteUser(store.approvedUsers[i]),
                ),
                if (i < store.approvedUsers.length - 1)
                  const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _BannerMessage extends StatelessWidget {
  const _BannerMessage({required this.message, required this.ok});

  final String message;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: ok ? Colors.green.shade300 : Colors.red.shade200,
        ),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: ok ? Colors.green.shade900 : Colors.red.shade800,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x33D4A017)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x147B1717),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppColors.header),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.headerDeep,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x33D4A017)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x147B1717),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.headerDeep, AppColors.header],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1A2A40),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: Color(0x33D4A017)),
          ),
          child,
        ],
      ),
    );
  }
}

class _PermChip extends StatelessWidget {
  const _PermChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.header,
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.headerDeep,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      side: BorderSide(
        color: selected ? AppColors.header : const Color(0x66D4A017),
      ),
      backgroundColor: AppColors.paper,
      showCheckmark: true,
      visualDensity: VisualDensity.compact,
    );
  }
}

class _PermToggle extends StatelessWidget {
  const _PermToggle({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0x147B1717) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? AppColors.header.withValues(alpha: 0.45)
                  : const Color(0x33D4A017),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? AppColors.header : AppColors.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected ? AppColors.headerDeep : AppColors.muted,
                  ),
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.circle_outlined,
                size: 18,
                color: selected ? AppColors.header : const Color(0x66D4A017),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.4,
        color: AppColors.muted,
      ),
    );
  }
}

class _PendingUserTile extends StatelessWidget {
  const _PendingUserTile({
    required this.user,
    required this.onApprove,
    required this.onReject,
  });

  final AppUser user;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final roleLabel = user.isAdmin ? 'Admin' : 'Staff';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x66D4A017)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            user.labelName,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          Text(
            user.email,
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0x88D4A017)),
            ),
            child: Text(
              'Requested: $roleLabel',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.headerDeep,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onApprove,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Approve'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.header,
                    side: const BorderSide(color: AppColors.header),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Reject'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UserManageTile extends StatelessWidget {
  const _UserManageTile({
    required this.user,
    required this.isMe,
    required this.onReset,
    required this.onSetRole,
    required this.onUpdatePerm,
    this.onDelete,
  });

  final AppUser user;
  final bool isMe;
  final VoidCallback onReset;
  final ValueChanged<String> onSetRole;
  final ValueChanged<UserPermissions> onUpdatePerm;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final roleLabel = user.isAdmin ? 'Admin' : 'Staff';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x44D4A017)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.header,
                child: Text(
                  user.labelName.isNotEmpty
                      ? user.labelName.characters.first.toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${user.labelName}${isMe ? ' (you)' : ''}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: Color(0xFF1A2A40),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: user.isAdmin
                      ? AppColors.header
                      : const Color(0xFFFFF1D0),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: user.isAdmin
                        ? AppColors.header
                        : const Color(0x88D4A017),
                  ),
                ),
                child: Text(
                  roleLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: user.isAdmin ? Colors.white : AppColors.headerDeep,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _SectionLabel('ROLE'),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'staff',
                label: Text('Staff'),
                icon: Icon(Icons.badge_outlined, size: 16),
              ),
              ButtonSegment(
                value: 'admin',
                label: Text('Admin'),
                icon: Icon(Icons.admin_panel_settings_outlined, size: 16),
              ),
            ],
            selected: {user.role},
            onSelectionChanged: isMe ? null : (s) => onSetRole(s.first),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return Colors.white;
                }
                return AppColors.headerDeep;
              }),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return AppColors.header;
                }
                return Colors.white;
              }),
            ),
          ),
          if (isMe)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'You cannot change your own role.',
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          const SizedBox(height: 14),
          const _SectionLabel('PERMISSIONS'),
          const SizedBox(height: 8),
          if (user.isAdmin)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x33D4A017)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.verified_rounded,
                      size: 18, color: AppColors.header),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Full access · all receipts & users',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.headerDeep,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _PermToggle(
                        label: 'Create',
                        icon: Icons.add_box_outlined,
                        selected: user.permissions.create,
                        onTap: () => onUpdatePerm(
                          user.permissions
                              .copyWith(create: !user.permissions.create),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PermToggle(
                        label: 'Edit',
                        icon: Icons.edit_outlined,
                        selected: user.permissions.edit,
                        onTap: () => onUpdatePerm(
                          user.permissions
                              .copyWith(edit: !user.permissions.edit),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _PermToggle(
                        label: 'Delete',
                        icon: Icons.delete_outline_rounded,
                        selected: user.permissions.delete,
                        onTap: () => onUpdatePerm(
                          user.permissions
                              .copyWith(delete: !user.permissions.delete),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PermToggle(
                        label: 'Sign',
                        icon: Icons.draw_outlined,
                        selected: user.permissions.sign,
                        onTap: () => onUpdatePerm(
                          user.permissions
                              .copyWith(sign: !user.permissions.sign),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0x33D4A017)),
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton.icon(
                onPressed: onReset,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.header,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.lock_reset_rounded, size: 18),
                label: Text(isMe ? 'Reset password' : 'Reset password'),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: onDelete,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFB71C1C),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
