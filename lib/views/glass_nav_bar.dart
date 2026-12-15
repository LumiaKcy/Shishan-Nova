// 悬浮液态玻璃底栏。规格取自妙腕桌面手机端的 LiquidGlassBar（miuix 柔光玻璃配方）：
// 64dp 高的居中胶囊，白色（深色为近黑）罩在加饱和的强模糊背景上，选中项是一枚
// 可按压、可拖动的浅灰药丸。Flutter 没有等价的边缘折射，这一项未移植。
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../theme/motion.dart';
import 'navigation_icon.dart';

import 'package:flutter/physics.dart';

const glassBarHeight = 64.0;
const glassBarBottomMargin = 12.0;
const _barInset = 4.0;
const _maxTabWidth = 72.0;

// 亮度 +0.06、饱和度 1.35：底下的内容透成柔和的色块而不是形状。
const _saturation = 1.35;
const _lift = 0.06 * 255;
const _lr = 0.2126 * (1 - _saturation);
const _lg = 0.7152 * (1 - _saturation);
const _lb = 0.0722 * (1 - _saturation);
const _softLight = ColorFilter.matrix(<double>[
  _lr + _saturation,
  _lg,
  _lb,
  0,
  _lift,
  _lr,
  _lg + _saturation,
  _lb,
  0,
  _lift,
  _lr,
  _lg,
  _lb + _saturation,
  0,
  _lift,
  0,
  0,
  0,
  1,
  0,
]);

class GlassNavBar extends StatefulWidget {
  final List<NavTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const GlassNavBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  State<GlassNavBar> createState() => _GlassNavBarState();
}

class _GlassNavBarState extends State<GlassNavBar>
    with TickerProviderStateMixin {
  /// 药丸位置，单位是「第几个标签」，拖动时为小数。
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );

  /// 手指按在底栏上：药丸变深、略微变宽。
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    reverseDuration: const Duration(milliseconds: 280),
  );

  bool _dragging = false;
  double _tabWidth = 0;

  int get _last => widget.tabs.length - 1;

  void _slideTo(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = index.toDouble();
      return;
    }
    _position.animateWith(
      SpringSimulation(
        Motion.spatialFast,
        _position.value,
        index.toDouble(),
        _position.velocity,
        snapToEnd: true,
      ),
    );
  }

  @override
  void didUpdateWidget(GlassNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.selectedIndex != widget.selectedIndex) {
      _slideTo(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _press.dispose();
    super.dispose();
  }

  void _onTapUp(TapUpDetails details) {
    _press.reverse();
    if (_tabWidth <= 0) return;
    final index = ((details.localPosition.dx - _barInset) / _tabWidth)
        .floor()
        .clamp(0, _last);
    if (index != widget.selectedIndex) widget.onSelected(index);
  }

  void _onDragStart(DragStartDetails _) {
    _dragging = true;
    _position.stop();
    _press.forward();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_tabWidth <= 0) return;
    _position.value = (_position.value + details.delta.dx / _tabWidth).clamp(
      0.0,
      _last.toDouble(),
    );
  }

  void _onDragEnd([DragEndDetails? _]) {
    _dragging = false;
    _press.reverse();
    final target = _position.value.round().clamp(0, _last);
    _slideTo(target);
    if (target != widget.selectedIndex) widget.onSelected(target);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final container = dark
        ? const Color(0xFF1C1C1E).withValues(alpha: 0.66)
        : Colors.white.withValues(alpha: 0.72);
    final pillRest = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.07);
    final pillPressed = dark
        ? Colors.white.withValues(alpha: 0.26)
        : Colors.black.withValues(alpha: 0.17);
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final count = widget.tabs.length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        glassBarBottomMargin + safeBottom,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _tabWidth = ((constraints.maxWidth - _barInset * 2) / count).clamp(
              0.0,
              _maxTabWidth,
            );
            return SizedBox(
              width: _tabWidth * count + _barInset * 2,
              height: glassBarHeight,
              child: CustomPaint(
                painter: _GlassShadowPainter(dark: dark),
                foregroundPainter: _GlassRimPainter(dark: dark),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(glassBarHeight / 2),
                  child: BackdropFilter(
                    filter: ImageFilter.compose(
                      outer: _softLight,
                      inner: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    ),
                    child: ColoredBox(
                      color: container,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (_) => _press.forward(),
                        onTapUp: _onTapUp,
                        onTapCancel: () {
                          if (!_dragging) _press.reverse();
                        },
                        onHorizontalDragStart: _onDragStart,
                        onHorizontalDragUpdate: _onDragUpdate,
                        onHorizontalDragEnd: _onDragEnd,
                        onHorizontalDragCancel: _onDragEnd,
                        child: Stack(
                          children: [
                            AnimatedBuilder(
                              animation: Listenable.merge([_position, _press]),
                              builder: (context, _) => Positioned(
                                left:
                                    _barInset +
                                    _position.value.clamp(
                                          0.0,
                                          _last.toDouble(),
                                        ) *
                                        _tabWidth,
                                top: _barInset,
                                width: _tabWidth,
                                height: glassBarHeight - _barInset * 2,
                                child: Transform.scale(
                                  scaleX: lerpDouble(1, 1.16, _press.value),
                                  child: DecoratedBox(
                                    decoration: ShapeDecoration(
                                      shape: const StadiumBorder(),
                                      color: Color.lerp(
                                        pillRest,
                                        pillPressed,
                                        _press.value,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(_barInset),
                              child: Row(
                                children: [
                                  for (var i = 0; i < count; i++)
                                    _GlassTabItem(
                                      tab: widget.tabs[i],
                                      width: _tabWidth,
                                      selected: i == widget.selectedIndex,
                                      onTap: () => widget.onSelected(i),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _GlassTabItem extends StatelessWidget {
  final NavTab tab;
  final double width;
  final bool selected;
  final VoidCallback onTap;

  const _GlassTabItem({
    required this.tab,
    required this.width,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // 参考实现里选中与未选中同色，这里让选中项用主色，保留华农绿的识别。
    final color = selected ? cs.primary : cs.onSurface;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: tab.label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              NavigationIcon(
                icon: tab.icon,
                selected: selected,
                color: cs.onSurface,
                selectedColor: cs.primary,
                size: 22,
              ),
              const SizedBox(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Text(
                  tab.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  // 胶囊高度固定，系统字号放大时标签最多放大到 1.3 倍。
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.3),
                  style: TextStyle(
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 只画在胶囊外侧的柔和投影，避免阴影透过半透明玻璃把底栏压暗。
class _GlassShadowPainter extends CustomPainter {
  final bool dark;

  const _GlassShadowPainter({required this.dark});

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(64)),
      Path()..addRRect(shape),
    );
    canvas.save();
    canvas.clipPath(outside);
    canvas.drawRRect(
      shape.shift(const Offset(0, 4)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.28 : 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassShadowPainter oldDelegate) =>
      oldDelegate.dark != dark;
}

/// 边缘高光：左上和右下亮、中段淡，模拟玻璃棱边受光。
class _GlassRimPainter extends CustomPainter {
  final bool dark;

  const _GlassRimPainter({required this.dark});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.5);
    final strength = dark ? 0.35 : 1.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.9 * strength),
            Colors.white.withValues(alpha: 0.18 * strength),
            Colors.white.withValues(alpha: 0.6 * strength),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassRimPainter oldDelegate) => oldDelegate.dark != dark;
}
