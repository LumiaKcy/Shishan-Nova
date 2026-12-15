/// 全部校园服务的唯一目录：首页常用入口、校园服务页和自定义面板都从这里取，
/// 不再各自维护一份标题与说明。
enum ServiceGroup {
  study('学业'),
  life('生活'),
  official('官网与办事');

  final String label;
  const ServiceGroup(this.label);
}

enum ServiceEntry {
  charging('充电桩', '空闲插孔', '电动车充电桩楼栋与空位查询', ServiceGroup.life),
  reminders('学习提醒', '课程与考试', '课程提醒、考试提醒与通知设置', ServiceGroup.study),
  exams('考试', '时间与地点', '学期查询、时间地点与座位详情', ServiceGroup.study),
  scores('成绩', '学分与绩点', '筛选课程、学分与绩点统计', ServiceGroup.study),
  calendar('校历', '学年与作息', '官方学年校历与作息时间，看过后可离线查看', ServiceGroup.study),
  freeRooms('空教室', '按时段筛选', '按日期、楼栋和节次查找空闲教室', ServiceGroup.study),
  rub('蹭课', '课程与安排', '搜索课程、教师与上课安排', ServiceGroup.study),
  catalog('学期课程', '学分与考核', '全部课程、无固定时间课程与学分', ServiceGroup.study),
  platform('补充考核方式', '本研平台', '从本研平台补充考核方式与学分', ServiceGroup.study),
  power('宿舍电量', '余额与趋势', '宿舍零点余额、余额趋势与低余额提醒', ServiceGroup.life),
  card('校园卡', '服务与指南', '官方余额流水入口、24h挂失、网点与故障排查', ServiceGroup.life),
  bus('实时校巴', '车辆与站点', '实时校巴线路、车辆位置与附近站点', ServiceGroup.life),
  southLake('南湖跑', '跑步记录', '官方各学期累计次数与按日期考勤流水', ServiceGroup.life),
  sports('体育', '成绩与运动', '体育课成绩、南湖跑、体测成绩与健康云官方入口', ServiceGroup.life),
  library('图书馆', '找书与选座', '馆藏检索、座位预约、选座、我的借阅、书名、作者与借阅状态', ServiceGroup.life),
  borrowing('我的借阅', '借阅说明', '查看在借图书、应还日期与逾期信息的方法', ServiceGroup.life),
  repair('宿舍报修', '办理指引', '学校官方报修操作指引', ServiceGroup.life),
  clubs('社团', '介绍与联系', '社团列表、图片、简介与联系信息', ServiceGroup.life),
  notices('通知与活动', '官方消息', '官网公开通知与近期活动', ServiceGroup.official),
  guides('办事指南', '官方流程', '本科生院官方办事流程', ServiceGroup.official),
  contacts('办事联系', '部门电话', '按事项查找部门与联系方式', ServiceGroup.official),
  campusGuides(
    '校园攻略',
    '生活与办事',
    '生活入门、办事联系、借阅与报修说明、官方办事指南',
    ServiceGroup.official,
  );

  /// 首页卡片标题、首页副标题、校园服务页说明、分组。
  final String title, short, description;
  final ServiceGroup group;
  const ServiceEntry(this.title, this.short, this.description, this.group);

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ||
        title.toLowerCase().contains(q) ||
        (this == ServiceEntry.bus && '校园交通 观光车 校车 公交 实时校车'.contains(q)) ||
        short.contains(q) ||
        description.contains(q) ||
        group.label.contains(q);
  }
}

/// 保留旧枚举以兼容自定义首页；目录中统一从校园攻略进入。
const guideOnlyServices = {
  ServiceEntry.card,
  ServiceEntry.borrowing,
  ServiceEntry.repair,
  ServiceEntry.guides,
  ServiceEntry.contacts,
};

const catalogServices = {
  ServiceEntry.charging,
  ServiceEntry.reminders,
  ServiceEntry.freeRooms,
  ServiceEntry.rub,
  ServiceEntry.library,
  ServiceEntry.calendar,
  ServiceEntry.power,
  ServiceEntry.bus,
  ServiceEntry.notices,
  ServiceEntry.clubs,
  ServiceEntry.campusGuides,
};

/// 首页默认 7 个常用入口，加上「全部服务」正好四列两行：可自定义。
/// 课表、成绩已有底栏入口，默认不再重复放在首页。
const defaultHomeServices = <ServiceEntry>[
  ServiceEntry.freeRooms,
  ServiceEntry.power,
  ServiceEntry.charging,
  ServiceEntry.calendar,
  ServiceEntry.library,
  ServiceEntry.rub,
  ServiceEntry.campusGuides,
];

/// 读取已保存的常用入口：未知或重复项忽略。null 表示从未设置，用默认值；
/// 空列表是用户主动清空，保留为空。
List<ServiceEntry> normalizeHomeServices(Iterable<String>? saved) {
  if (saved == null) return List.unmodifiable(defaultHomeServices);
  final known = {for (final s in ServiceEntry.values) s.name: s};
  final out = <ServiceEntry>[];
  for (final id in saved) {
    // Keep the guide reachable in old layouts without duplicating it.
    if (id == 'card' && saved.contains('campusGuides')) continue;
    if (id == 'seats' && saved.contains('library')) continue;
    final s = switch (id) {
      'card' => ServiceEntry.campusGuides,
      'seats' => ServiceEntry.library,
      _ => known[id],
    };
    if (s != null && !out.contains(s)) out.add(s);
  }
  return List.unmodifiable(out);
}
