import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// Placeholder rows shaped like the list that is about to appear, so the page
/// keeps its layout instead of collapsing to a lone spinner. Pulses gently;
/// stays still when the system asks to reduce motion.
class SkeletonList extends StatefulWidget {
  final int rows;
  final bool leading;
  final String? label;
  const SkeletonList({
    super.key,
    this.rows = 4,
    this.leading = true,
    this.label,
  });

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _pulse.stop();
      _pulse.value = .5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );
    return Semantics(
      label: widget.label ?? '正在加载',
      liveRegion: true,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.label != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10, left: 4),
                  child: Text(
                    widget.label!,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ),
              FadeTransition(
                opacity: Tween(begin: .45, end: 1.0).animate(
                  CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < widget.rows; i++)
                      Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerLow,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(i == 0 ? 20 : 6),
                            bottom: Radius.circular(
                              i == widget.rows - 1 ? 20 : 6,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (widget.leading) ...[
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              const SizedBox(width: 14),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  bar(i.isEven ? .62 : .48, 14),
                                  const SizedBox(height: 8),
                                  bar(i.isEven ? .86 : .74, 10),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Native progress shown while the app drives a school page in the background.
/// Names the current step, counts seconds and, when the school is slow, says
/// so plainly instead of leaving a spinner that looks stuck.
class SyncProgressPanel extends StatefulWidget {
  final String status;
  final List<String> steps;
  final int step;
  final VoidCallback? onOpenPage;
  const SyncProgressPanel({
    super.key,
    required this.status,
    this.steps = const [],
    this.step = 0,
    this.onOpenPage,
  });

  @override
  State<SyncProgressPanel> createState() => _SyncProgressPanelState();
}

class _SyncProgressPanelState extends State<SyncProgressPanel> {
  int _seconds = 0;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final seconds = _seconds;
    final slow = seconds >= 10;
    final step = widget.step.clamp(
      0,
      widget.steps.isEmpty ? 0 : widget.steps.length - 1,
    );
    return Material(
      color: cs.surface,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const MorphLoader(size: 40),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            widget.status,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      Text(
                        '$seconds 秒',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  if (widget.steps.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    for (var i = 0; i < widget.steps.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            _StepMark(done: i < step, current: i == step),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                widget.steps[i],
                                style: TextStyle(
                                  fontWeight: i == step
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: i <= step
                                      ? cs.onSurface
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 16),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(
                      slow
                          ? '学校系统响应较慢，通常 10–30 秒内完成。可以停留在这里，不需要重复点击。'
                          : '正在后台打开学校页面，读取后自动返回。',
                      key: ValueKey(slow),
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (widget.onOpenPage != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: widget.onOpenPage,
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: const Text('查看学校页面'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 步骤标记：完成时对勾弹出，其余状态直接切换。
class _StepMark extends StatelessWidget {
  final bool done;
  final bool current;
  const _StepMark({required this.done, required this.current});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, color) = done
        ? (Icons.check_circle_rounded, cs.primary)
        : current
        ? (Icons.radio_button_checked_rounded, cs.primary)
        : (Icons.radio_button_unchecked_rounded, cs.outlineVariant);
    return AnimatedSwitcher(
      duration: Motion.time(context, const Duration(milliseconds: 350)),
      reverseDuration: Duration.zero,
      switchInCurve: const Cubic(.42, 1.67, .21, .90),
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween(begin: .5, end: 1.0).animate(animation),
        child: child,
      ),
      child: Icon(icon, key: ValueKey(icon), size: 20, color: color),
    );
  }
}

/// Material 3 Expressive 的变形加载指示器：几种圆润形状依次变换并缓慢旋转。
/// Flutter 没有对应组件，这里自绘。系统要求减少动画时停在静止形状。
class MorphLoader extends StatefulWidget {
  final double size;
  const MorphLoader({super.key, this.size = 48});

  @override
  State<MorphLoader> createState() => _MorphLoaderState();
}

class _MorphLoaderState extends State<MorphLoader>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 650 * _LoaderPainter.shapes.length),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _turn.stop();
      _turn.value = 0;
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        painter: _LoaderPainter(_turn, Theme.of(context).colorScheme.primary),
      ),
    ),
  );
}

class _LoaderPainter extends CustomPainter {
  final Animation<double> turn;
  final Color color;
  _LoaderPainter(this.turn, this.color) : super(repaint: turn);

  static double _petals(double angle, int count, double depth) =>
      1 - depth + depth * math.cos(angle * count);
  static double _ellipse(double angle, double ratio) =>
      ratio /
      math.sqrt(
        math.pow(ratio * math.cos(angle), 2) + math.pow(math.sin(angle), 2),
      );

  /// 各形状在某个角度上的半径（最大为 1）。数量须为 4 的倍数：每次变形转 90°，
  /// 一轮转满整圈，首尾才接得上。
  static final shapes = <double Function(double)>[
    (a) => _petals(a, 10, .09),
    (a) => _petals(a, 9, .06),
    (a) => _petals(a, 5, .07),
    (a) => _ellipse(a, .64),
    (a) => _petals(a, 8, .10),
    (a) => _petals(a, 4, .13),
    (a) => _petals(a, 6, .08),
    (a) => _ellipse(a, .80),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final position = turn.value * shapes.length;
    final index = position.floor() % shapes.length;
    // 稍微越过目标再回来，与 M3E 的空间弹簧一致。
    final morph = const Cubic(
      .39,
      1.29,
      .35,
      .98,
    ).transform(position - position.floor());
    final from = shapes[index], to = shapes[(index + 1) % shapes.length];
    final radius = size.shortestSide / 2 * .92;
    final rotation = (index + morph) * math.pi / 2 + turn.value * math.pi * 2;
    final path = Path();
    const points = 120;
    for (var i = 0; i < points; i++) {
      final angle = i / points * math.pi * 2;
      final r = radius * (from(angle) + (to(angle) - from(angle)) * morph);
      final p = Offset.fromDirection(angle + rotation, r);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.translate(size.width / 2, size.height / 2);
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LoaderPainter oldDelegate) => oldDelegate.color != color;
}
