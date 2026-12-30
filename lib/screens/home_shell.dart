import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/app_store.dart';
import '../theme.dart';
import '../widgets/premium_sheets.dart';
import 'admin_screen.dart';
import 'profile_screen.dart';
import 'bill_list_screen.dart';
import 'new_create_screen.dart';
import 'receipt_list_screen.dart';
import 'signature_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _openProfile() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
  }

  Future<void> _confirmExitApp() async {
    final ok = await showPremiumConfirmSheet(
      context,
      title: 'Exit app?',
      message: 'Are you sure you want to leave વિશ્વકર્મા ફાઉન્ડેશન - મોરબી?',
      cancelLabel: 'Stay',
      confirmLabel: 'Exit',
      icon: Icons.exit_to_app_rounded,
      destructive: true,
    );
    if (ok == true) {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final user = store.currentUser!;

    final pages = <Widget>[
      const ReceiptListScreen(),
      const BillListScreen(),
      if (store.canCreate) const NewCreateScreen(),
      if (store.canSign) const SignatureScreen(),
      if (user.isAdmin) const AdminScreen(),
    ];

    final items = <_NavItem>[
      const _NavItem(
        icon: Icons.receipt_long_outlined,
        activeIcon: Icons.receipt_long_rounded,
        label: 'Receipts',
      ),
      const _NavItem(
        icon: Icons.request_quote_outlined,
        activeIcon: Icons.request_quote_rounded,
        label: 'Bills',
      ),
      if (store.canCreate)
        const _NavItem(
          icon: Icons.add_rounded,
          activeIcon: Icons.add_rounded,
          label: 'New',
          isCreate: true,
        ),
      if (store.canSign)
        const _NavItem(
          icon: Icons.draw_outlined,
          activeIcon: Icons.draw_rounded,
          label: 'Sign',
        ),
      if (user.isAdmin)
        _NavItem(
          icon: Icons.admin_panel_settings_outlined,
          activeIcon: Icons.admin_panel_settings_rounded,
          label: 'Admin',
          badge: store.pendingUsers.isEmpty ? null : store.pendingUsers.length,
        ),
    ];

    final index = _index.clamp(0, pages.length - 1);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _confirmExitApp();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          centerTitle: false,
          titleSpacing: 12,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  /* border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.85),
                  width: 1.2,
                ),*/
                ),
                padding: const EdgeInsets.all(3),
                child: Image.asset(
                  'assets/vishwakarma_logo.webp',
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.account_balance, color: Colors.white),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'વિશ્વકર્મા ફાઉન્ડેશન - મોરબી',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Text(
                    user.isAdmin ? 'Admin' : 'Staff',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Profile',
              onPressed: _openProfile,
              icon: const Icon(Icons.account_circle_rounded, size: 28),
            ),
          ],
        ),
        body: pages[index],
        bottomNavigationBar: items.length > 1
            ? _PremiumBottomNav(
                items: items,
                selectedIndex: index,
                onSelect: (i) => setState(() => _index = i),
              )
            : null,
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badge,
    this.isCreate = false,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int? badge;

  /// Shown as the big round + in the center instead of a normal tab.
  final bool isCreate;
}

class _PremiumBottomNav extends StatelessWidget {
  const _PremiumBottomNav({
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<_NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const double _createSize = 62;
  static const double _createRaise = 18;

  Widget _tab(int i) => Expanded(
    child: _NavTab(
      item: items[i],
      selected: i == selectedIndex,
      onTap: () => onSelect(i),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final createIndex = items.indexWhere((e) => e.isCreate);
    final hasCreate = createIndex >= 0;
    final tabs = [
      for (var i = 0; i < items.length; i++)
        if (i != createIndex) i,
    ];
    final leftCount = (tabs.length + 1) ~/ 2;

    return SafeArea(
      minimum: EdgeInsets.fromLTRB(AppInsets.pageH, 0, AppInsets.pageH, 8),
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Padding(
            // Real space for the raised button, so its top part is tappable too.
            padding: EdgeInsets.only(top: hasCreate ? _createRaise : 0),
            child: _bar(
              hasCreate
                  ? [
                      // Equal halves keep the + centered for any tab count.
                      Expanded(
                        child: Row(
                          children: [
                            for (final i in tabs.take(leftCount)) _tab(i),
                          ],
                        ),
                      ),
                      const SizedBox(width: _createSize + 8),
                      Expanded(
                        child: Row(
                          children: [
                            for (final i in tabs.skip(leftCount)) _tab(i),
                          ],
                        ),
                      ),
                    ]
                  : [for (final i in tabs) _tab(i)],
            ),
          ),
          if (hasCreate)
            _CreateButton(
              size: _createSize,
              item: items[createIndex],
              selected: createIndex == selectedIndex,
              onTap: () => onSelect(createIndex),
            ),
        ],
      ),
    );
  }

  Widget _bar(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0x33D4A017)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A7B1717),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(children: children),
    );
  }
}

class _CreateButton extends StatelessWidget {
  const _CreateButton({
    required this.size,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final double size;
  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.label,
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppColors.accent : AppColors.header,
          elevation: 6,
          shadowColor: AppColors.headerDeep,
          shape: CircleBorder(
            side: BorderSide(
              color: selected ? AppColors.header : AppColors.accent,
              width: 3,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox.square(
              dimension: size,
              child: Icon(
                item.icon,
                size: 38,
                color: selected ? AppColors.headerDeep : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: selected
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.headerDeep, AppColors.header],
                  )
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Badge(
                isLabelVisible: item.badge != null,
                smallSize: 8,
                label: Text(
                  '${item.badge ?? ''}',
                  style: const TextStyle(fontSize: 9),
                ),
                backgroundColor: AppColors.accent,
                textColor: AppColors.ink,
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  size: 20,
                  color: selected ? Colors.white : AppColors.muted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
