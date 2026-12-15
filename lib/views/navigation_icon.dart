import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// Material Symbols Rounded 的三个导航图标，只保留 FILL 轴（assets/fonts/NavSymbols.ttf）。
abstract final class NavSymbols {
  static const today = IconData(0xe81a, fontFamily: 'NavSymbols');
  static const timetable = IconData(0xebcc, fontFamily: 'NavSymbols');
  static const academics = IconData(0xe80c, fontFamily: 'NavSymbols');
}

class NavTab {
  final IconData icon;
  final String label;

  const NavTab({required this.icon, required this.label});
}

/// 未选中描边、选中实心，沿字体的 FILL 轴连续过渡。
class NavigationIcon extends StatelessWidget {
  const NavigationIcon({
    super.key,
    required this.icon,
    required this.selected,
    required this.color,
    required this.selectedColor,
    this.size = 24,
  });

  final IconData icon;
  final bool selected;
  final Color color, selectedColor;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: selected ? 1 : 0),
    duration: Motion.time(context, Motion.effectsTime),
    curve: Motion.emphasized,
    builder: (context, t, _) => Icon(
      icon,
      size: size,
      fill: t,
      color: Color.lerp(color, selectedColor, t),
    ),
  );
}
