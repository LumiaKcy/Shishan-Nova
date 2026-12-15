import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'official_links.dart';
import 'adaptive_layout.dart';

const chargingUrl = 'https://bus.hzau.edu.cn/cdz/';

List<Map> chargers(Map data, String query, bool only) {
  final now = data['server_time'] as num;
  return (data['devices'] as List)
      .whereType<Map>()
      .map((d) {
        final ports = (d['ports'] as List)
            .whereType<Map>()
            .where(
              (p) =>
                  p['status'] == 'free' &&
                  p['checked_at'] is num &&
                  (now - p['checked_at']).abs() < 600,
            )
            .map((p) => p['number'])
            .toList();
        return {...d, 'available': ports};
      })
      .where(
        (d) =>
            (!only || d['available'].isNotEmpty) &&
            '${d['group']} ${d['name']}'.contains(query.trim()),
      )
      .toList();
}

class Charging extends StatefulWidget {
  final Future<Map> Function()? fetch;
  const Charging({super.key, this.fetch});
  @override
  State<Charging> createState() => _Charging();
}

class _Charging extends State<Charging> {
  String q = '';
  bool only = false;
  Future<Map> load() async {
    if (widget.fetch != null) return widget.fetch!();
    final r = await http
        .get(Uri.parse('${chargingUrl}api/status'))
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) throw const FormatException();
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    if (d['error'] != null ||
        d['devices'] is! List ||
        d['server_time'] is! num) {
      throw const FormatException();
    }
    return d;
  }

  final search = TextEditingController();
  final scroll = ScrollController();
  String zone = '全部';
  static const areas = ['荟园', '博园', '南苑', '宝积苑', '后勤家园'];
  Map? data;
  bool busy = false, failed = false;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    scroll.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final fresh = await load();
      chargers(fresh, '', false);
      if (mounted) {
        setState(() {
          data = fresh;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void reset() {
    search.clear();
    setState(() {
      zone = '全部';
      q = '';
      only = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final groups = <String, List<Map>>{};
    final source = data;
    if (source != null) {
      for (final d in chargers(source, q, only)) {
        final name = (d['group'] ?? d['name']).toString();
        final area = areas.where(name.startsWith).firstOrNull ?? '其他';
        if (zone == '全部' || zone == area) (groups[name] ??= []).add(d);
      }
    }
    final ordered = groups.entries.toList()
      ..sort((a, b) {
        final n = freeCount(b.value).compareTo(freeCount(a.value));
        return n != 0 ? n : a.key.compareTo(b.key);
      });
    final devices = groups.values.expand((v) => v);
    final time = source == null
        ? ''
        : DateTime.fromMillisecondsSinceEpoch(
            (source['server_time'] * 1000).round(),
          ).toString().substring(11, 16);
    return Scaffold(
      appBar: AppBar(
        title: const Text('充电桩'),
        actions: [
          IconButton(
            tooltip: '刷新空位',
            onPressed: busy ? null : refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: '数据来源',
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              useSafeArea: true,
              builder: (context) => SafeArea(
                child: ListTile(
                  title: const Text('充电桩在哪儿（华农版）'),
                  subtitle: const Text('仅统计查询时近 10 分钟确认空闲的插孔。到场前请刷新，以现场为准。'),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => openOfficialLink(context, chargingUrl),
                ),
              ),
            ),
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ContentWidth(
          maxWidth: 1000,
          child: RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                if (source != null)
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: cs.primary,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -20,
                          bottom: -30,
                          child: Icon(
                            Icons.ev_station_rounded,
                            size: 158,
                            color: cs.onPrimary.withValues(alpha: .11),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                          child: DefaultTextStyle(
                            style: Theme.of(context).textTheme.bodyMedium!
                                .copyWith(color: cs.onPrimary),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.bolt_rounded,
                                      color: cs.onPrimary,
                                      size: 20,
                                    ),
                                    Expanded(
                                      child: Text(
                                        q.trim().isNotEmpty
                                            ? '匹配结果'
                                            : zone == '全部'
                                            ? '全校空位'
                                            : zone,
                                      ),
                                    ),
                                    Text('$time 查询'),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 10,
                                  children: [
                                    Text(
                                      '${freeCount(devices)}',
                                      style: const TextStyle(
                                        fontSize: 44,
                                        fontWeight: FontWeight.w800,
                                        height: 1.15,
                                      ),
                                    ),
                                    const Text(
                                      '个空闲插孔',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${groups.length} 个地点  ·  ${devices.length} 台设备',
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(),
                  ),
                if (failed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(source == null ? '暂时无法获取空位' : '刷新失败，当前为上次查询结果'),
                    trailing: TextButton(
                      onPressed: refresh,
                      child: const Text('重试'),
                    ),
                  ),
                const SizedBox(height: 14),
                TextField(
                  controller: search,
                  onChanged: (v) => setState(() => q = v),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: cs.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide.none,
                    ),
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: '搜索楼栋或设备，如荟园21栋',
                    suffixIcon: q.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清空搜索',
                            onPressed: () {
                              search.clear();
                              setState(() => q = '');
                            },
                            icon: const Icon(Icons.close),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final a in ['全部', ...areas, '其他'])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            showCheckmark: false,
                            label: Text(a),
                            selected: zone == a,
                            onSelected: (_) => setState(() => zone = a),
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '空位优先',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    FilterChip(
                      label: const Text('只看有空位'),
                      selected: only,
                      onSelected: (v) => setState(() => only = v),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (source != null && ordered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Icon(Icons.search_off_rounded, size: 40),
                        const SizedBox(height: 10),
                        const Text('没有符合条件的充电桩'),
                        TextButton(onPressed: reset, child: const Text('清除筛选')),
                      ],
                    ),
                  ),
                LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth >= 720
                        ? (box.maxWidth - 12) / 2
                        : box.maxWidth;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        for (final g in ordered)
                          SizedBox(
                            key: ValueKey(g.key),
                            width: width,
                            child: _Station(g.key, g.value),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

int freeCount(Iterable<Map> items) =>
    items.fold<int>(0, (n, d) => n + (d['available'] as List).length);

class _Station extends StatelessWidget {
  final String name;
  final List<Map> devices;
  const _Station(this.name, this.devices);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final free = freeCount(devices);
    final total = devices.fold<int>(
      0,
      (n, d) => n + (int.tryParse('${d['count']}') ?? 0),
    );
    final sorted = devices.toList()
      ..sort(
        (a, b) => (b['available'] as List).length.compareTo(
          (a['available'] as List).length,
        ),
      );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
    );
    return Material(
      color: cs.surfaceContainerLow,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: shape,
        collapsedShape: shape,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        title: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 6),
            DecoratedBox(
              decoration: BoxDecoration(
                color: free > 0
                    ? cs.primaryContainer
                    : cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 4,
                  horizontal: 10,
                ),
                child: Text(
                  free > 0 ? '$free 空闲' : '暂无空位',
                  style: TextStyle(
                    color: free > 0
                        ? cs.onPrimaryContainer
                        : cs.onSurfaceVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        subtitle: Text('${devices.length} 台设备 · 共 $total 个插孔'),
        children: [
          for (final d in sorted) ...[
            const Divider(height: 20),
            Row(
              children: [
                Expanded(child: Text('${d['name']}')),
                Text(
                  '${d['available'].length} / ${d['count']} 空闲',
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (d['available'].isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final n in d['available'])
                        Semantics(
                          label: '空闲插孔 $n',
                          excludeSemantics: true,
                          child: Container(
                            alignment: Alignment.center,
                            width: 36,
                            height: 34,
                            decoration: BoxDecoration(
                              color: cs.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$n',
                              style: TextStyle(
                                color: cs.onPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
