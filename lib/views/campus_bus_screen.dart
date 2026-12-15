import '../services/bundled_stations.dart';

import 'dart:async';

import 'bus_map.dart';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' show DateFormat;

import '../services/live_bus.dart';
import 'adaptive_layout.dart';

class CampusBusScreen extends StatefulWidget {
  const CampusBusScreen({super.key, this.client});
  final http.Client? client;
  @override
  State<CampusBusScreen> createState() => _BusState();
}

class _BusState extends State<CampusBusScreen> with WidgetsBindingObserver {
  late final api = LiveBus(widget.client ?? http.Client());
  List<BusLine> lines = LiveBus.parseLines(bundledStations);
  bool bundled = true;
  Map<String, List<BusPoint>> vehicles = {};
  int index = 0, target = 0;
  void _select(int i) => setState(() {
    target = i;
    focus = null;
  });
  Timer? timer;
  bool busy = false, failed = false, active = true;
  bool showMap = true;
  String? focus;
  DateTime? updated;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    timer?.cancel();
    if (active) _load();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (widget.client == null) api.client.close();
    super.dispose();
  }

  Future<void> _load() async {
    if (busy || !active) return;
    timer?.cancel();
    setState(() => busy = true);
    try {
      const limit = Duration(seconds: 10);
      if (bundled) {
        final fetched = await api.lines().timeout(limit);
        if (!mounted) return;
        setState(() {
          final old = lines[index];
          index = fetched.indexWhere((l) => l.id == old.id);
          if (index < 0) index = 0;
          target = fetched[index].stops.indexWhere(
            (s) => s.name == old.stops[target].name,
          );
          if (target < 0) target = 0;
          lines = fetched;
          bundled = false;
        });
      }
      if (!active) return;
      final next = await api.vehicles().timeout(limit);
      if (!mounted) return;
      vehicles = next;
      updated = DateTime.now();
      failed = false;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (active) timer = Timer(Duration(seconds: failed ? 30 : 5), _load);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final line = lines.isEmpty ? null : lines[index];
    final cars = vehicles[line?.id] ?? const <BusPoint>[];
    final now = DateTime.now();
    final live = cars.where((p) => !failed && p.fresh(now)).toList();
    final predictions = line?.arrivals(target, live, now) ?? <Arrival>[];
    final cs = Theme.of(context).colorScheme;
    final colors = [
      cs.primary,
      cs.tertiary,
      Brightness.dark == Theme.of(context).brightness
          ? Colors.lightBlueAccent
          : Colors.blue.shade800,
    ];
    final color = colors[index % colors.length];
    final date = DateFormat('HH:mm:ss');
    return Scaffold(
      appBar: AppBar(
        title: const Text('实时校巴'),
        actions: [
          IconButton(
            tooltip: '刷新车辆位置',
            onPressed: busy ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ContentWidth(
          maxWidth: 900,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (bundled) const Text('当前显示内置线路 · 实际站点以学校最新安排为准'),
              if (failed)
                Card.filled(
                  child: ListTile(
                    title: const Text('校巴数据更新失败'),
                    subtitle: Text(
                      updated == null ? '请检查网络，稍后自动重试' : '仅展示上次记录，稍后自动重试',
                    ),
                    trailing: TextButton(
                      onPressed: busy ? null : _load,
                      child: const Text('重试'),
                    ),
                  ),
                ),
              if (updated == null && busy) const LinearProgressIndicator(),
              if (line != null) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (i, r) in lines.indexed)
                      ChoiceChip(
                        label: Text(r.name),
                        selected: i == index,
                        onSelected: (_) => setState(() {
                          index = i;
                          target = 0;
                          focus = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  key: ValueKey((index, target)),
                  initialValue: target,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '候车站',
                    prefixIcon: Icon(Icons.place_outlined),
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final (i, p) in line.stops.indexed)
                      DropdownMenuItem(
                        value: i,
                        child: Text(p.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (i) {
                    if (i != null) _select(i);
                  },
                ),
                const SizedBox(height: 10),
                Card.filled(
                  margin: EdgeInsets.zero,
                  color: cs.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    // 卡片默认用深色正文，压在华农绿上看不清，整块改用配套的浅色。
                    child: DefaultTextStyle(
                      style: Theme.of(context).textTheme.bodyMedium!
                          .copyWith(color: cs.onPrimaryContainer),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            '预计到站 · 本机估算',
                            style: TextStyle(fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 6),
                          if (predictions.isEmpty)
                            Text(
                              failed
                                  ? '等待定位恢复'
                                  : updated == null
                                  ? '正在获取车辆位置'
                                  : '暂无可估算的来车',
                              style: const TextStyle(
                                fontSize: 22,
                                height: 1.27,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          for (final a in predictions)
                            Wrap(
                              spacing: 12,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '约 ${a.minutes} 分钟',
                                  style: const TextStyle(
                                    fontSize: 24,
                                    height: 1.33,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '${a.car.name} → ${a.toward}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          if (updated != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              '${live.length} 辆有近期定位 · ${date.format(updated!)} 更新',
                              style: const TextStyle(
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('站点图')),
                    ButtonSegment(value: true, label: Text('离线地图')),
                  ],
                  selected: {showMap},
                  onSelectionChanged: (v) => setState(() => showMap = v.single),
                ),
                const SizedBox(height: 12),
                if (showMap) ...[
                  BusMap(
                    key: ValueKey(line),
                    line: line,
                    cars: live,
                    color: color,
                    target: target,
                    focus: focus,
                    select: _select,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '橙色为候车站 · 点站切换，双指缩放。连线仅示意站序。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                ],
                Text('车辆位置', style: Theme.of(context).textTheme.titleMedium),
                if (updated != null && !failed && cars.isEmpty)
                  const Text('当前线路暂无车辆定位'),
                for (final p in cars)
                  Builder(
                    builder: (context) {
                      final stop = line.nearest(p);
                      final fresh = live.contains(p);
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.directions_bus_rounded,
                          color: fresh ? color : cs.outline,
                        ),
                        title: Text('${p.name} · ${stop.name}附近'),
                        subtitle: Text(
                          '距站点直线约 ${p.distance(stop).round()} 米 · ${fresh ? '定位' : '历史记录'} ${p.time == null ? '时间未知' : (fresh ? date : DateFormat('MM-dd HH:mm:ss')).format(p.time!.toLocal())}',
                        ),
                        selected: fresh && focus == p.name,
                        onTap: !showMap || !fresh
                            ? null
                            : () => setState(
                                () => focus = focus == p.name ? null : p.name,
                              ),
                      );
                    },
                  ),
                const Divider(),
                Text(
                  '沿途站点 · ${line.stops.length} 站',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (!showMap) const Text('点击站名切换候车站。车辆按最近站点归类，不代表已经到站。'),
                for (final (i, stop) in line.stops.indexed)
                  Builder(
                    builder: (context) {
                      final nearby = live
                          .where((p) => line.nearest(p) == stop)
                          .toList();
                      return ListTile(
                        dense: true,
                        selected: target == i,
                        selectedTileColor: cs.secondaryContainer,
                        onTap: () => _select(i),
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: target == i
                              ? cs.primary
                              : cs.surfaceContainerHighest,
                          foregroundColor: target == i
                              ? cs.onPrimary
                              : cs.onSurface,
                          child: Text('${i + 1}'),
                        ),
                        subtitle: nearby.isEmpty
                            ? null
                            : Text(
                                nearby
                                    .map(
                                      (p) =>
                                          '${p.name} · ${p.distance(stop).round()} 米',
                                    )
                                    .join('\n'),
                              ),
                        title: Text(stop.name),
                        trailing: target == i
                            ? const Text('候车站')
                            : nearby.isNotEmpty
                            ? Icon(Icons.directions_bus_rounded, color: color)
                            : null,
                      );
                    },
                  ),
                const Text(
                  '数据来自华农智慧校巴，每 5 秒刷新。定位超过 2 分钟或时间未知的车辆不在图上显示。按航向、站间距离、车速及每站约 20 秒停靠估算，非官方预报。停车、方向不明或定位超过 1 分钟时不估算。',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
