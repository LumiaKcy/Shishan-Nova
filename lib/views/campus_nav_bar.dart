import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'navigation_icon.dart';

/// 手机上的普通底栏：Material 3 Expressive 样式，选中项为胶囊加实心图标，文字常显。
class CampusNavBar extends StatelessWidget {
  final List<NavTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const CampusNavBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return NavigationBarTheme(
      data: NavigationBarThemeData(
        height: 76,
        elevation: 0,
        backgroundColor: cs.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: cs.primaryContainer,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: cs.primary,
                )
              : TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurfaceVariant,
                ),
        ),
      ),
      child: NavigationBar(
        animationDuration: Motion.time(context, Motion.spatialTime),
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected,
        destinations: [
          for (final (index, tab) in tabs.indexed)
            NavigationDestination(
              icon: NavigationIcon(
                icon: tab.icon,
                selected: index == selectedIndex,
                color: cs.onSurfaceVariant,
                selectedColor: cs.onPrimaryContainer,
              ),
              label: tab.label,
            ),
        ],
      ),
    );
  }
}
