import 'package:flutter/material.dart';

import '../controllers/campus_controller.dart';
import '../controllers/service_request.dart';
import '../models/campus_services.dart';
import 'components.dart';
import 'official_classrooms_screen.dart';
import 'service_components.dart';

class FreeRoomScreen extends StatefulWidget {
  final CampusController controller;
  const FreeRoomScreen({super.key, required this.controller});
  @override
  State<FreeRoomScreen> createState() => _FreeRoomScreenState();
}

class _FreeRoomScreenState extends State<FreeRoomScreen> {
  final _request = ServiceRequest<List<FreeRoom>>();
  FreeRoomQuery _query = FreeRoomQuery(date: DateTime.now());
  final Set<int> _slots = {};
  bool _onlyFree = false;
  void _change({DateTime? date, int? building, String? block, int? floor}) {
    final b = building ?? _query.building, k = block ?? _query.block;
    final f = floor ?? _query.floor,
        allowed = FreeRoomQuery.availableFloors(b, k);
    setState(
      () => _query = FreeRoomQuery(
        date: date ?? _query.date,
        building: b,
        block: k,
        floor: allowed.contains(f) ? f : allowed.first,
      ),
    );
    _request.invalidate();
  }

  Future<void> _search() async {
    final query = _query;
    await _request.run(
      () async => parseFreeRooms({
        'data': [
          [0, 1, 0, 0, 0],
          [0, 0, 0, 0, 0],
          [null, 2, 3, 0, 0],
        ],
      }, query),
    );
  }

  @override
  void dispose() {
    _request.dispose();
    super.dispose();
  }

  Color _color(BuildContext context, RoomStatus s) => switch (s) {
    RoomStatus.free => Theme.of(context).colorScheme.primary,
    RoomStatus.busy => Theme.of(context).colorScheme.error,
    RoomStatus.exam => Theme.of(context).colorScheme.tertiary,
    RoomStatus.borrowed => Theme.of(context).colorScheme.secondary,
    RoomStatus.unknown => Theme.of(context).colorScheme.onSurfaceVariant,
  };
  @override
  Widget build(BuildContext context) => !widget.controller.state.demo
      ? OfficialClassroomsScreen(controller: widget.controller)
      : ListenableBuilder(
          listenable: _request,
          builder: (context, _) {
            final rows = _request.value
                ?.where((r) => !_onlyFree || r.freeFor(_slots))
                .toList();
            final slots = (_slots.isEmpty ? {0, 1, 2, 3, 4} : _slots).toList()
              ..sort();
            return ServiceFrame(
              title: '空教室',
              demo: widget.controller.state.demo,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _query.date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (date != null && mounted) _change(date: date);
                    },
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text(_query.dateText),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      ServiceChoice(
                        label: '教学楼',
                        value: FreeRoomQuery.buildings[_query.building],
                        options: FreeRoomQuery.buildings,
                        onChanged: (v) => _change(
                          building: FreeRoomQuery.buildings.indexOf(v),
                        ),
                      ),
                      if (_query.hasBlock)
                        ServiceChoice(
                          label: '楼座',
                          value: _query.block,
                          options: const ['A', 'B', 'C'],
                          onChanged: (v) => _change(block: v),
                        ),
                      ServiceChoice(
                        label: '楼层',
                        value: '${_query.floor} 楼',
                        options: FreeRoomQuery.availableFloors(
                          _query.building,
                          _query.block,
                        ).map((f) => '$f 楼').toList(),
                        onChanged: (v) =>
                            _change(floor: int.parse(v.split(' ').first)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _request.busy ? null : _search,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('查询空教室'),
                  ),
                  const SizedBox(height: 16),
                  Text('节次筛选', style: Theme.of(context).textTheme.titleMedium),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        label: const Text('全部时段'),
                        selected: _slots.isEmpty,
                        onSelected: (_) => setState(_slots.clear),
                      ),
                      for (var i = 0; i < 5; i++)
                        FilterChip(
                          label: Text(roomPeriods[i]),
                          selected: _slots.contains(i),
                          onSelected: (yes) => setState(() {
                            if (yes) {
                              _slots.add(i);
                            } else {
                              _slots.remove(i);
                            }
                          }),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('只看所选时段均空闲的教室'),
                    value: _onlyFree,
                    onChanged: (v) => setState(() => _onlyFree = v),
                  ),
                  ServiceFeedback(request: _request, retry: _search),
                  if (_request.value != null)
                    Text(
                      '${_query.label} · ${rows!.length} 间',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  if (rows != null && rows.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: [
                          const DataColumn(label: Text('教室')),
                          for (final i in slots)
                            DataColumn(label: Text(roomPeriods[i])),
                        ],
                        rows: rows
                            .map(
                              (r) => DataRow(
                                cells: [
                                  DataCell(Text('${r.number}')),
                                  for (final i in slots)
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            r.periods[i] == RoomStatus.free
                                                ? Icons
                                                      .check_circle_outline_rounded
                                                : Icons.circle,
                                            size: 14,
                                            color: _color(
                                              context,
                                              r.periods[i],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(roomStatusLabel(r.periods[i])),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  if (rows != null && rows.isEmpty)
                    EmptyState(
                      icon: Icons.meeting_room_outlined,
                      title: _request.value!.isEmpty
                          ? '没有返回教室数据'
                          : '没有符合筛选的空教室',
                      subtitle: '可调整日期、楼栋或时段。未知状态不会当作空闲。',
                    ),
                  if (!_request.requested)
                    const EmptyState(
                      icon: Icons.meeting_room_outlined,
                      title: '找一间自习教室',
                      subtitle: '选择日期和教学楼后查询，再按节次筛选。',
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    '可横向滑动查看状态。接口以 1–2、3–4、5–6、7–8、9–11 节分段，不能区分同段中的单节或第 12 节。教室号按原版楼层和返回行序展示。\n\n排课数据可能未覆盖临时借用、考试和现场占用，以实际使用情况为准。',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            );
          },
        );
}
