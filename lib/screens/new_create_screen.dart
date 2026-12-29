import 'package:flutter/material.dart';

import '../theme.dart';
import 'bill_form_screen.dart';
import 'receipt_form_screen.dart';

/// Bottom nav "New" — receipt or bill form via top tabs.
class NewCreateScreen extends StatelessWidget {
  const NewCreateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: const Color(0xFFFFF1D0),
            elevation: 0,
            child: Container(
              margin: EdgeInsets.fromLTRB(AppInsets.pageH, 8, AppInsets.pageH, 0),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x33D4A017)),
              ),
              child: TabBar(
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: Colors.white,
                unselectedLabelColor: AppColors.muted,
                indicator: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(
                    colors: [AppColors.headerDeep, AppColors.header],
                  ),
                ),
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
                tabs: const [
                  Tab(text: 'New Receipt'),
                  Tab(text: 'New Bill'),
                ],
              ),
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [
                ReceiptFormScreen(),
                BillFormScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}