import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'navigation_icon.dart';

const navBarHeight = 64.0;

/// 手机底栏，规格取自 CampusCopilot 的 m3-navbar：64dp 高、只留图标，
/// 选中项是 64×36 的胶囊。文字留给读屏和长按提示。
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
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: navBarHeight,
        child: Row(
          children: [
            for (final (index, tab) in tabs.indexed)
              Expanded(
                child: _NavItem(
                  tab: tab,
                  selected: index == selectedIndex,
                  onTap: () => onSelected(index),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _NavItem extends StatefulWidget {
  final NavTab tab;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _pressed = false, _focused = false;

  void _press(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      inMutuallyExclusiveGroup: true,
      label: widget.tab.label,
      child: Tooltip(
        message: widget.tab.label,
        excludeFromSemantics: true,
        // 用原始指针事件：点击识别会等一小段时间，快速点按时来不及缩小。
        child: Listener(
          onPointerDown: (_) => _press(true),
          onPointerUp: (_) => _press(false),
          onPointerCancel: (_) => _press(false),
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: Center(
              child: AnimatedScale(
                scale: _pressed ? .92 : 1,
                duration: Motion.time(context, Motion.pressTime),
                curve: Motion.overshoot,
                child: AnimatedContainer(
                  width: 64,
                  height: 36,
                  duration: Motion.time(context, Motion.effectsTime),
                  curve: Motion.emphasized,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: cs.primaryContainer.withValues(
                      alpha: widget.selected ? 1 : 0,
                    ),
                    shape: StadiumBorder(
                      // 键盘和遥控操作时仍要看得到焦点。
                      side:
                          _focused &&
                              FocusManager.instance.highlightMode ==
                                  FocusHighlightMode.traditional
                          ? BorderSide(color: cs.onSurface, width: 2)
                          : BorderSide.none,
                    ),
                  ),
                  child: NavigationIcon(
                    icon: widget.tab.icon,
                    selected: widget.selected,
                    color: cs.onSurfaceVariant,
                    selectedColor: cs.onPrimaryContainer,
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
