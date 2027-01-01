import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'ui.dart';

typedef Tab1 = ({IconData icon, IconData active, String label});

/// Navigasi bawah dengan penanda yang bergeser. Tombol tengah bisa ditonjolkan.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.tabs, required this.index, required this.onTap, this.feature});
  final List<Tab1> tabs;
  final int index;
  final ValueChanged<int> onTap;
  final int? feature;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        child: SafeArea(top: false, child: Container(
          height: 68, decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.line))),
          child: LayoutBuilder(builder: (_, c) {
            final w = c.maxWidth / tabs.length;
            return Stack(children: [
              AnimatedPositioned(duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 300), curve: Curves.easeOutCubic, left: w * index + w / 2 - 16, top: 0, child: Container(width: 32, height: 3.5, decoration: const BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.vertical(bottom: Radius.circular(4))))),
              Row(children: [
                for (final (i, t) in tabs.indexed)
                  Expanded(child: Semantics(selected: i == index, button: true, label: t.label, excludeSemantics: true, onTap: () => onTap(i), child: InkResponse(onTap: () => onTap(i), radius: 44, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (i == feature) Container(width: 46, height: 34, decoration: BoxDecoration(color: AppColors.action, borderRadius: BorderRadius.circular(17)), child: Icon(t.active, color: Colors.white, size: 22)) else AnimatedScale(scale: i == index ? 1.08 : 1, duration: const Duration(milliseconds: 200), child: Icon(i == index ? t.active : t.icon, color: i == index ? AppColors.action : AppColors.muted, size: 25)),
                    const Gap(3), Text(t.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: i == index ? FontWeight.w700 : FontWeight.w600, color: i == index ? AppColors.dark : AppColors.muted)),
                  ])))),
              ]),
            ]);
          }),
        )),
      );
}
