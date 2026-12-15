import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Material 3 Expressive 动效参数，取自 AndroidX ExpressiveMotionTokens.kt。
/// 位移、大小和形状用 spatial（略有回弹），颜色和透明度用 effects（不回弹）。
abstract final class Motion {
  static final spatialFast = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 800,
    ratio: .6,
  );
  static final spatial = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 380,
    ratio: .8,
  );
  static final effects = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 1600,
    ratio: 1,
  );

  /// 只接受时长与曲线的组件（翻页、隐式动画）用这一组。
  static const spatialCurve = Cubic(.38, 1.21, .22, 1);
  static const spatialTime = Duration(milliseconds: 500);
  static const effectsCurve = Cubic(.34, .80, .34, 1);
  static const effectsTime = Duration(milliseconds: 200);

  /// 底栏用的曲线，取自 CampusCopilot 的 --md-emphasized 与 --md-spring。
  static const emphasized = Cubic(.2, 0, 0, 1);
  static const overshoot = Cubic(.34, 1.56, .64, 1);
  static const pressTime = Duration(milliseconds: 300);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// 系统要求减少动画时为零。
  static Duration time(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;

  /// 从当前位置和速度出发，弹到 [target]；中途改变目标也不会跳变。
  static TickerFuture spring(
    AnimationController controller,
    double target,
    SpringDescription description,
  ) => controller.animateWith(
    SpringSimulation(
      description,
      controller.value,
      target,
      controller.velocity,
      snapToEnd: true,
    ),
  );
}

/// 保留各页状态与滚动位置的切页容器，新页面短促淡入。
class FadeIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });

  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: Motion.effectsTime,
    value: 1,
  );
  late final _curve = CurvedAnimation(
    parent: _fade,
    curve: Motion.effectsCurve,
  );

  /// 不从全透明开始，慢设备上也不会闪一帧空白。
  late final _opacity = Tween(begin: .35, end: 1.0).animate(_curve);

  @override
  void didUpdateWidget(FadeIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    if (Motion.reduced(context)) {
      _fade.value = 1;
    } else {
      _fade.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    child: IndexedStack(index: widget.index, children: widget.children),
  );
}

/// 可点的色块：按住时圆角变为 [pressed]，松手弹回。
class MorphInk extends StatefulWidget {
  final BorderRadius radius;
  final BorderRadius pressed;
  final Color color;
  final VoidCallback? onTap;
  final Widget child;
  const MorphInk({
    super.key,
    required this.radius,
    required this.pressed,
    required this.color,
    required this.onTap,
    required this.child,
  });

  @override
  State<MorphInk> createState() => _MorphInkState();
}

class _MorphInkState extends State<MorphInk>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController.unbounded(vsync: this, value: 0);

  void _highlight(bool down) {
    if (Motion.reduced(context)) return;
    Motion.spring(_press, down ? 1 : 0, Motion.spatialFast);
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _press,
    // 回弹会略微越过两端，圆角本身不能为负。
    builder: (context, child) => Material(
      color: widget.color,
      borderRadius: BorderRadius.lerp(
        widget.radius,
        widget.pressed,
        _press.value.clamp(-.3, 1.3),
      ),
      animationDuration: Duration.zero,
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
    child: InkWell(
      onTap: widget.onTap,
      onHighlightChanged: widget.onTap == null ? null : _highlight,
      child: widget.child,
    ),
  );
}

/// 详情从被点的那一行展开，返回时收回。列表一直保留，滚动位置不变。
class ExpandFromRow extends StatefulWidget {
  final Widget list;

  /// 为 null 时显示列表。
  final Widget? detail;

  /// 被点的行在屏幕上的位置；拿不到时从顶部一条展开。
  final Rect? origin;
  const ExpandFromRow({
    super.key,
    required this.list,
    required this.detail,
    this.origin,
  });

  @override
  State<ExpandFromRow> createState() => _ExpandFromRowState();
}

class _ExpandFromRowState extends State<ExpandFromRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _open;
  Widget? _shown;

  // 不能用带初值的 late 字段：首次读取可能已在 didUpdateWidget 里，拿到的是新值。
  @override
  void initState() {
    super.initState();
    _shown = widget.detail;
    _open = AnimationController.unbounded(
      vsync: this,
      value: widget.detail == null ? 0 : 1,
    )..addStatusListener((_) => _settle());
  }

  void _settle() {
    if (!_open.isAnimating && mounted) {
      setState(() {
        if (widget.detail == null) _shown = null;
      });
    }
  }

  @override
  void didUpdateWidget(ExpandFromRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.detail != null) _shown = widget.detail;
    final opened = widget.detail != null;
    if (opened == (oldWidget.detail != null)) return;
    if (Motion.reduced(context)) {
      _open.value = opened ? 1 : 0;
      if (!opened) _shown = null;
    } else {
      Motion.spring(_open, opened ? 1 : 0, Motion.spatial);
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  Rect _originIn(Size size) {
    final global = widget.origin;
    final box = context.findRenderObject();
    if (global == null || box is! RenderBox || !box.hasSize) {
      return Rect.fromLTWH(0, 0, size.width, 72);
    }
    return box.globalToLocal(global.topLeft) & global.size;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shown = _shown;
    final covered =
        shown != null && widget.detail != null && !_open.isAnimating;
    return Stack(
      fit: StackFit.expand,
      children: [
        // 完全展开后不再绘制列表，也不让读屏读到。
        Offstage(
          offstage: covered,
          child: TickerMode(enabled: !covered, child: widget.list),
        ),
        if (shown != null)
          LayoutBuilder(
            builder: (context, box) => AnimatedBuilder(
              animation: _open,
              builder: (context, child) {
                final t = _open.value;
                final full = Offset.zero & box.biggest;
                final rect = Rect.lerp(
                  _originIn(box.biggest),
                  full,
                  t.clamp(0.0, 1.0),
                )!;
                return ClipRRect(
                  clipper: _RowClipper(
                    RRect.fromRectAndRadius(
                      rect,
                      Radius.circular(20 * (1 - t).clamp(0.0, 1.0)),
                    ),
                  ),
                  child: ColoredBox(
                    // 底色也从透明开始，原来那一行先淡出，不会突然变空白。
                    color: Color.lerp(
                      cs.surfaceContainerLow,
                      cs.surface,
                      t.clamp(0.0, 1.0),
                    )!.withValues(alpha: (t / .25).clamp(0.0, 1.0)),
                    child: Opacity(
                      opacity: ((t - .15) / .5).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, rect.top),
                        child: child,
                      ),
                    ),
                  ),
                );
              },
              child: shown,
            ),
          ),
      ],
    );
  }
}

class _RowClipper extends CustomClipper<RRect> {
  final RRect rect;
  const _RowClipper(this.rect);
  @override
  RRect getClip(Size size) => rect;
  @override
  bool shouldReclip(_RowClipper oldClipper) => oldClipper.rect != rect;
}

/// 数值变化时短暂滚动到新值；首次出现直接显示，读屏始终读最终值。
class RollingNumber extends StatelessWidget {
  final double? value;
  final TextStyle? style;
  const RollingNumber({super.key, required this.value, this.style});

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    if (value == null) return Text('—', style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: Motion.time(context, const Duration(milliseconds: 350)),
      curve: Motion.effectsCurve,
      builder: (_, shown, _) => Text(
        shown.toStringAsFixed(2),
        semanticsLabel: value.toStringAsFixed(2),
        style: style,
      ),
    );
  }
}
