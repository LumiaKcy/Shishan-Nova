import 'package:flutter/material.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../services/library_seats.dart';
import 'school_account_screen.dart';

class LibrarySeats extends StatefulWidget {
  final CampusController controller;
  final SeatService? service;
  const LibrarySeats({super.key, required this.controller, this.service});
  @override
  State<LibrarySeats> createState() => _State();
}

class _State extends State<LibrarySeats> {
  late final api = widget.service ?? SeatService();
  final scroll = ScrollController();
  int room = 1, day = 0;
  bool busy = false, login = false, power = false, window = false;
  String date = '', message = '';
  List<Seat>? seats;
  Seat? seat;
  Slot? start, end;
  List<Slot> times = [];
  bool get demo => widget.controller.state.demo;
  @override
  void dispose() {
    if (widget.service == null) api.dispose();
    scroll.dispose();
    super.dispose();
  }

  void reset() {
    seats = null;
    seat = null;
    start = end = null;
    times = [];
    message = '';
    login = false;
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
      login = false;
    });
    try {
      await fn();
    } catch (e) {
      message = e is ApiException ? e.message : '暂时无法读取学校座位信息，请稍后重试。';
      login = e is ApiException && e.expired;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> search() => run(() async {
    reset();
    date = DateTime.now().add(Duration(days: day)).toString().substring(0, 10);
    seats = demo
        ? [
            for (int i = 1; i <= 18; i++)
              (
                id: '$i',
                number: i.toString().padLeft(3, '0'),
                power: i.isEven,
                window: i % 3 == 0,
              ),
          ]
        : await api.search(date, room);
  });
  Future<void> choose(Seat selected, [Slot? from]) => run(() async {
    if (scroll.hasClients) scroll.jumpTo(0);
    seat = selected;
    start = from;
    end = null;
    times = [];
    times = demo
        ? [
            for (
              int i = from == null ? 8 : int.parse(from.value) + 1;
              i <= (from == null ? 18 : 20);
              i++
            )
              (value: '$i', label: '$i:00'),
          ]
        : await api.times(date, selected, from);
    if (times.isEmpty) message = '当前没有可选时段，请更换座位或开始时间。';
  });
  Future<void> confirm() async {
    final chosen = seat!, a = start!, b = end!;
    final summary =
        '$date  ${a.label} – ${b.label}\n${readingRooms[room]} · ${chosen.number} 号';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认预约'),
        content: Text(summary),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('提交预约'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true || demo) return;
    await run(() async {
      reset();
      final result = await api.book(date, chosen, a, b);
      message = '$result\n$summary';
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final filtered = seats
        ?.where((s) => (!power || s.power) && (!window || s.window))
        .toList();
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.all(18),
      children: [
        Text('选择阅览室', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          initialValue: room,
          isExpanded: true,
          decoration: InputDecoration(
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
            prefixIcon: const Icon(Icons.location_on_outlined),
          ),
          items: [
            for (final e in readingRooms.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: busy
              ? null
              : (n) => setState(() {
                  room = n!;
                  reset();
                }),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final d in [0, 1])
              ChoiceChip(
                label: Text(d == 0 ? '今天' : '明天'),
                selected: day == d,
                onSelected: busy
                    ? null
                    : (_) => setState(() {
                        day = d;
                        reset();
                      }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: busy ? null : search,
          icon: const Icon(Icons.event_seat_outlined),
          label: Text(demo ? '预览选座' : '查询空位'),
        ),
        if (busy) const LinearProgressIndicator(),
        if (message.isNotEmpty)
          Card.filled(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(message),
            ),
          ),
        if (login)
          OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    await openSchoolAccount(context, widget.controller);
                    if (mounted && widget.controller.schoolPortalConnected) {
                      await search();
                    }
                  },
            child: const Text('连接学校账号'),
          ),
        if (filtered != null) ...[
          const SizedBox(height: 12),
          Text(
            '$date · ${filtered.length} 个空位',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final k in ['有电源', '靠窗'])
                FilterChip(
                  label: Text(k),
                  selected: k == '有电源' ? power : window,
                  onSelected: busy
                      ? null
                      : (v) => setState(() {
                          if (k == '有电源') {
                            power = v;
                          } else {
                            window = v;
                          }
                          seat = null;
                          start = end = null;
                          times = [];
                        }),
                ),
            ],
          ),
          if (seat != null) ...[
            const Divider(),
            Text(
              '${seat!.number} 号 · ${start == null ? '选择开始时间' : '从 ${start!.label} 开始，选择结束时间'}',
            ),
            if (start != null)
              TextButton(
                onPressed: busy ? null : () => choose(seat!),
                child: const Text('重选开始时间'),
              ),
            Wrap(
              spacing: 6,
              children: [
                for (final t in times)
                  ChoiceChip(
                    label: Text(t.label),
                    selected: t == end,
                    onSelected: busy
                        ? null
                        : (_) {
                            if (start == null) {
                              choose(seat!, t);
                            } else {
                              setState(() => end = t);
                            }
                          },
                  ),
              ],
            ),
            if (end != null)
              FilledButton(
                onPressed: demo || busy ? null : confirm,
                child: Text(demo ? '演示模式不提交预约' : '预约此座位'),
              ),
            const Divider(),
          ],
          if (filtered.isEmpty) const Text('暂无符合条件的座位，请更换条件。'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in filtered)
                ChoiceChip(
                  showCheckmark: false,
                  selectedColor: cs.primaryContainer,
                  selected: s == seat,
                  label: Text(s.number),
                  labelStyle: s == seat
                      ? TextStyle(color: cs.onPrimaryContainer)
                      : null,
                  onSelected: busy ? null : (_) => choose(s),
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        const Text('选中座位后查看可约时段。仅供本人预约，请按时到馆签到。'),
      ],
    );
  }
}
