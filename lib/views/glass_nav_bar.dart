// 悬浮液态玻璃底栏，材质与动效移植自 miuix 的 GlassNavigationBar
// （https://github.com/compose-miuix-ui/miuix，Apache-2.0）：模糊后的背景在胶囊边缘
// 折射，再叠三层混色和双光源棱边；指示胶囊的前后两缘用不同弹簧，移动时会被拉长。
// 着色器滤镜只有 Impeller 支持，其他渲染后端退回加饱和的模糊玻璃。
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/motion.dart';
import 'navigation_icon.dart';

const glassBarHeight = 56.0;
const glassBarBottomMargin = 12.0;
const _contentPadding = 8.0;

/// 指示胶囊比标签格每侧多出的宽度。
const _overhang = 5.0;
const _indicatorInset = 3.0;
const _maxTabWidth = 88.0;

// 模糊半径 20dp 按 miuix 的 0.45 换算为 sigma；边带与厚度由 3x 像素换算为 dp。
const _blurSigma = 9.0;
const _lensEdge = 20.0;
const _lensThickness = 80 / 3;

SpringDescription _spring(double damping, double response) =>
    SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: math.pow(2 * math.pi / response, 2).toDouble(),
      ratio: damping,
    );
final _leadSpring = _spring(.7, .4);
final _trailSpring = _spring(.75, .5);
final _dragSpring = _spring(1, .15);
final _dragTrailSpring = _spring(1, .3);

/// 目标可以中途改变的弹簧，按帧向前推算，用于跟手。
class _FollowSimulation extends Simulation {
  SpringDescription spring = _dragSpring;
  double target = 0;
  bool active = false;
  double _x = 0, _v = 0, _time = 0;

  void start(double x, double velocity) {
    _x = x;
    _v = velocity;
    _time = 0;
    active = true;
  }

  void _advance(double time) {
    final dt = time - _time;
    if (dt <= 0) return;
    final step = SpringSimulation(spring, _x, target, _v);
    _x = step.x(dt);
    _v = step.dx(dt);
    _time = time;
  }

  @override
  double x(double time) {
    _advance(time);
    return _x;
  }

  @override
  double dx(double time) {
    _advance(time);
    return _v;
  }

  @override
  bool isDone(double time) {
    _advance(time);
    return (_x - target).abs() < .001 && _v.abs() < .01;
  }
}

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

/// 两个着色器整个进程只编译一次；加载失败时保持模糊玻璃。
Future<(ui.FragmentProgram, ui.FragmentProgram)>? _programs;
Future<(ui.FragmentProgram, ui.FragmentProgram)> _loadPrograms() =>
    _programs ??= (
      ui.FragmentProgram.fromAsset('shaders/glass_backdrop.frag'),
      ui.FragmentProgram.fromAsset('shaders/glass_edge.frag'),
    ).wait;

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
  /// 指示胶囊左右两缘，单位是「第几个标签」，窗口变宽变窄时不用重算。
  late final AnimationController _left = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  late final AnimationController _right = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex + 1.0,
  );
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
    reverseDuration: const Duration(milliseconds: 300),
  );

  final _leftFollow = _FollowSimulation(), _rightFollow = _FollowSimulation();
  final _barKey = GlobalKey();
  ui.FragmentShader? _backdrop, _edge;
  Rect? _rect;
  Animation<double>? _cover;
  bool _covered = false;

  bool _touching = false;
  int _pressedIndex = -1;
  double _tabWidth = 0, _grab = 0;

  int get _last => widget.tabs.length - 1;

  @override
  void initState() {
    super.initState();
    _loadShaders();
  }

  Future<void> _loadShaders() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    try {
      final (backdrop, edge) = await _loadPrograms();
      if (!mounted) return;
      setState(() {
        _backdrop = backdrop.fragmentShader();
        _edge = edge.fragmentShader();
      });
    } catch (error) {
      debugPrint('玻璃着色器不可用：$error');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cover = ModalRoute.of(context)?.secondaryAnimation;
    if (cover == _cover) return;
    _cover?.removeStatusListener(_onCover);
    _cover = cover?..addStatusListener(_onCover);
  }

  /// 上层页面进出时整页会平移缩放，折射用的屏幕坐标会对不上，这段时间先关掉折射。
  void _onCover(AnimationStatus status) {
    final covered = status != AnimationStatus.dismissed;
    if (mounted && covered != _covered) setState(() => _covered = covered);
  }

  @override
  void didUpdateWidget(GlassNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_touching && oldWidget.selectedIndex != widget.selectedIndex) {
      _settle();
    }
  }

  @override
  void dispose() {
    _cover?.removeStatusListener(_onCover);
    _left.dispose();
    _right.dispose();
    _press.dispose();
    _backdrop?.dispose();
    _edge?.dispose();
    super.dispose();
  }

  void _run(AnimationController edge, double target, SpringDescription spring) {
    _leftFollow.active = _rightFollow.active = false;
    if (Motion.reduced(context)) {
      edge.value = target;
    } else {
      edge.animateWith(
        SpringSimulation(
          spring,
          edge.value,
          target,
          edge.velocity,
          snapToEnd: true,
        ),
      );
    }
  }

  /// 朝移动方向的一缘用快弹簧，另一缘用慢弹簧，胶囊途中被拉长。
  void _moveTo(double left) {
    final toLeft = left <= _left.value;
    _run(_left, left, toLeft ? _leadSpring : _trailSpring);
    _run(_right, left + 1, toLeft ? _trailSpring : _leadSpring);
  }

  void _settle() => _moveTo(widget.selectedIndex.toDouble());

  double _slot(double dx) =>
      _tabWidth <= 0 ? 0 : (dx - _contentPadding) / _tabWidth;
  int _indexAt(double dx) => _slot(dx).floor().clamp(0, _last);

  void _onDown(PointerDownEvent event) {
    if (_touching) return;
    _touching = true;
    _press.forward();
    final index = _indexAt(event.localPosition.dx);
    setState(() => _pressedIndex = index);
    _moveTo(index.toDouble());
    _grab = _slot(event.localPosition.dx) - index;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_tabWidth <= 0) return;
    final max = _last.toDouble();
    final left = (_slot(details.localPosition.dx) - _grab).clamp(0.0, max);
    final index = _indexAt(details.localPosition.dx);
    if (index != _pressedIndex) setState(() => _pressedIndex = index);
    final dx = details.delta.dx;
    // 前缘紧跟手指，后缘慢半拍，拖动时胶囊自然拉长，停下就收拢。
    _follow(_left, _leftFollow, left, dx > 0 ? _dragTrailSpring : _dragSpring);
    _follow(
      _right,
      _rightFollow,
      left + 1,
      dx < 0 ? _dragTrailSpring : _dragSpring,
    );
  }

  void _follow(
    AnimationController edge,
    _FollowSimulation follow,
    double target,
    SpringDescription spring,
  ) {
    if (Motion.reduced(context)) {
      edge.value = target;
      return;
    }
    follow
      ..target = target
      ..spring = spring;
    // 已经在跟手时只换目标，不能重启动画：重启后的第一帧进度是 0，
    // 手指每帧都在动的话胶囊就会一直停在原地。
    if (follow.active && edge.isAnimating) return;
    follow.start(edge.value, edge.velocity);
    edge.animateWith(follow);
  }

  void _release([int? index]) {
    if (!_touching) return;
    _touching = false;
    _press.reverse();
    setState(() => _pressedIndex = -1);
    if (index != null && index != widget.selectedIndex) {
      widget.onSelected(index);
    }
    // 等上层提交选择后再归位；没有换成时胶囊弹回原处。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_touching) _settle();
    });
  }

  void _measure() {
    final box = _barKey.currentContext?.findRenderObject();
    if (!mounted || box is! RenderBox || !box.hasSize || _covered) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect != _rect) setState(() => _rect = rect);
  }

  Widget _glass(bool dark) {
    final shader = _backdrop;
    if (shader == null) {
      return BackdropFilter(
        filter: ui.ImageFilter.compose(
          outer: _softLight,
          inner: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        ),
        child: ColoredBox(
          color: dark
              ? const Color(0xFF1C1C1E).withValues(alpha: 0.66)
              : Colors.white.withValues(alpha: 0.72),
          child: const SizedBox.expand(),
        ),
      );
    }
    final rect = _rect;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final lens = rect != null && !_covered;
    final values = [
      for (final v in [
        rect?.left ?? 0,
        rect?.top ?? 0,
        rect?.width ?? 0,
        rect?.height ?? 0,
        lens ? _lensEdge : 0.0,
        _lensThickness,
      ])
        v * ratio,
      dark ? 1.0 : 0.0,
    ];
    // 前两个 uniform 是纹理尺寸，由引擎写入。
    for (final (i, v) in values.indexed) {
      shader.setFloat(i + 2, v);
    }
    // 两层并列而不是嵌套：第二层读到的是模糊后的整屏内容，坐标仍是屏幕坐标。
    return Stack(
      fit: StackFit.expand,
      children: [
        BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: _blurSigma, sigmaY: _blurSigma),
          child: const SizedBox.expand(),
        ),
        BackdropFilter(
          filter: ui.ImageFilter.shader(shader),
          child: const SizedBox.expand(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final tint = dark ? Colors.white : Colors.black;
    final rest = tint.withValues(alpha: dark ? 0.12 : 0.06);
    final held = tint.withValues(alpha: dark ? 0.26 : 0.16);
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final count = widget.tabs.length;
    if (_backdrop != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }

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
            _tabWidth = ((constraints.maxWidth - _contentPadding * 2) / count)
                .clamp(0.0, _maxTabWidth);
            final width = _tabWidth * count + _contentPadding * 2;
            return SizedBox(
              key: _barKey,
              width: width,
              height: glassBarHeight,
              child: CustomPaint(
                painter: _GlassShadowPainter(dark: dark),
                foregroundPainter: _edge == null
                    ? _GlassRimPainter(dark: dark)
                    : _GlassEdgePainter(
                        shader: _edge!,
                        dark: dark,
                        pixel: 1 / MediaQuery.devicePixelRatioOf(context),
                      ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(glassBarHeight / 2),
                  child: Stack(
                    children: [
                      Positioned.fill(child: _glass(dark)),
                      Listener(
                        onPointerDown: _onDown,
                        // 手势识别先处理点按和拖动；都没认领（如竖着滑开）时也要松开。
                        onPointerUp: (_) => scheduleMicrotask(() {
                          if (mounted) _release();
                        }),
                        onPointerCancel: (_) => _release(),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) =>
                              _release(_indexAt(d.localPosition.dx)),
                          onHorizontalDragUpdate: _onDragUpdate,
                          onHorizontalDragEnd: (d) {
                            // 手指滑出底栏较远再松开，视为放弃选择。
                            final y = d.localPosition.dy;
                            final away = y < -48 || y > glassBarHeight + 48;
                            _release(
                              away ? null : _indexAt(d.localPosition.dx),
                            );
                          },
                          child: Stack(
                            children: [
                              AnimatedBuilder(
                                animation: Listenable.merge([
                                  _left,
                                  _right,
                                  _press,
                                ]),
                                builder: (context, _) {
                                  double edge(double slot, double overhang) =>
                                      (_contentPadding +
                                              slot * _tabWidth +
                                              overhang)
                                          .clamp(
                                            _indicatorInset,
                                            width - _indicatorInset,
                                          );
                                  final a = edge(_left.value, -_overhang);
                                  final b = math.max(
                                    a,
                                    edge(_right.value, _overhang),
                                  );
                                  return Positioned(
                                    left: a,
                                    width: b - a,
                                    top: _indicatorInset,
                                    bottom: _indicatorInset,
                                    child: Transform.scale(
                                      scale: 1 - .1 * _press.value,
                                      child: DecoratedBox(
                                        decoration: ShapeDecoration(
                                          shape: const StadiumBorder(),
                                          color: Color.lerp(
                                            rest,
                                            held,
                                            _press.value,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: _contentPadding,
                                ),
                                child: Row(
                                  children: [
                                    for (var i = 0; i < count; i++)
                                      AnimatedOpacity(
                                        opacity: i == _pressedIndex ? .6 : 1,
                                        duration: Motion.time(
                                          context,
                                          Motion.effectsTime,
                                        ),
                                        child: _GlassTabItem(
                                          tab: widget.tabs[i],
                                          width: _tabWidth,
                                          selected: i == widget.selectedIndex,
                                          onTap: () => widget.onSelected(i),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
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
    // miuix 里选中与未选中同色，这里让选中项用主色，保留华农绿的识别。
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
                size: 24,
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
      shape.shift(const Offset(0, 2)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.24 : 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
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

/// miuix 的棱边光：上下各一个方向光，描边以相加方式叠加。
class _GlassEdgePainter extends CustomPainter {
  final ui.FragmentShader shader;
  final bool dark;
  final double pixel;

  const _GlassEdgePainter({
    required this.shader,
    required this.dark,
    required this.pixel,
  });

  /// 光源位置换算为相对参考点的单位方向，再接上强度。
  static List<double> _light(double x, double y, double strength) {
    final dx = x - .5, dy = y - .7;
    final length = math.max(math.sqrt(dx * dx + dy * dy), 1e-6);
    return [dx / length, dy / length, 0, strength];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final values = [
      size.width,
      size.height,
      .8,
      1.2,
      .1,
      pixel,
      ..._light(.2, .5, dark ? .4 : .5),
      ..._light(.7, .8, dark ? .2 : .3),
    ];
    for (final (i, v) in values.indexed) {
      shader.setFloat(i, v);
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = shader
        ..blendMode = BlendMode.plus,
    );
  }

  @override
  bool shouldRepaint(_GlassEdgePainter oldDelegate) =>
      oldDelegate.dark != dark ||
      oldDelegate.pixel != pixel ||
      oldDelegate.shader != shader;
}
