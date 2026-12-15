enum HomeModule {
  overview('今日课程', '今天的课程状态与下一堂课'),
  arrangements('今天的安排', '按节次显示当天课程'),
  shortcuts('常用功能', '自选的常用入口与全部服务'),
  exams('最近考试', '已查询的近期考试安排'),
  unscheduled('无固定时间课程', '其他课程与学期课程清单入口');

  final String label;
  final String description;
  const HomeModule(this.label, this.description);
}

const defaultHomeOrder = HomeModule.values;

List<HomeModule> normalizeHomeOrder(Iterable<String>? saved) {
  final known = {for (final module in HomeModule.values) module.name: module};
  final order = <HomeModule>[];
  for (final id in saved ?? const <String>[]) {
    final module = known[id];
    if (module != null && !order.contains(module)) order.add(module);
  }
  for (final module in defaultHomeOrder) {
    if (!order.contains(module)) order.add(module);
  }
  return List.unmodifiable(order);
}

/// Keep configured column assignments even when a data-dependent module is
/// temporarily absent. Empty modules do not produce blank cards.
List<List<HomeModule>> homeModuleColumns(
  List<HomeModule> order,
  Set<HomeModule> visible,
) => [
  [
    for (var i = 0; i < order.length; i += 2)
      if (visible.contains(order[i])) order[i],
  ],
  [
    for (var i = 1; i < order.length; i += 2)
      if (visible.contains(order[i])) order[i],
  ],
];
