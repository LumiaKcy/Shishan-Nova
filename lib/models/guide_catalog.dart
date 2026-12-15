import 'service_catalog.dart';

/// 说明型入口统一归入攻略；枚举及旧快捷入口保留，避免丢失用户配置。
class GuideTopic {
  final String title, category, summary, keywords, source;
  final String? url;
  final ServiceEntry service;
  const GuideTopic(
    this.title,
    this.category,
    this.summary,
    this.keywords,
    this.source,
    this.service, {
    this.url,
  });
  bool matches(String query) =>
      searchMatches('$title $category $summary $keywords', query);
}

bool searchMatches(String text, String query) {
  final haystack = text.toLowerCase();
  return query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .every(haystack.contains);
}

const guideTopics = <GuideTopic>[
  GuideTopic(
    '校园卡使用与补办',
    '生活入门',
    '挂失、补卡、服务网点与故障排查',
    '校园卡丢了 丢卡 补卡 挂失 充值 饭卡 一卡通 校园卡余额 流水 网点 解冻',
    '信息技术中心',
    ServiceEntry.card,
  ),
  GuideTopic(
    '宿舍用电与报修',
    '生活入门',
    '购电与宿舍故障的官方办理路径',
    '宿舍没电 断电 跳闸 灯坏了 维修 漏水 空调 公寓',
    '后勤保障部',
    ServiceEntry.repair,
  ),
  GuideTopic(
    '图书借阅与电子资源',
    '校园资源',
    '图书馆个人服务与校外资源访问说明',
    '借书 还书 续借 到期 文献 数据库 论文 图书馆',
    '图书馆 / 信息技术中心',
    ServiceEntry.borrowing,
  ),
  GuideTopic(
    '实时校巴地图',
    '生活入门',
    '查看校巴位置和沿途站点',
    '校园交通 观光车 校巴 校车 公交 坐车 找站点',
    '数智后勤 · 智慧校巴',
    ServiceEntry.bus,
  ),
  GuideTopic(
    '学务办理指南',
    '学习办事',
    '本科生院公开流程，支持收藏和查看原文',
    '选课 补考 缓考 成绩复核 学分认定 转专业 休学 复学 学籍',
    '本科生院',
    ServiceEntry.guides,
  ),
  GuideTopic(
    '办事部门与联系方式',
    '学习办事',
    '学籍、资助、校园网及宿舍事务的负责部门',
    '找谁 电话 办公地点 校园网 断网 上网 邮箱 学生事务中心',
    '学校各部门官网',
    ServiceEntry.contacts,
  ),
  GuideTopic(
    '校园网与电子邮箱',
    '生活入门',
    '无线网、有线网、自助服务和学生邮箱开通说明',
    '校园网 断网 网络设置 上网 邮箱 邮件 wifi',
    '信息技术中心 · 2025-09-02 发布',
    ServiceEntry.contacts,
    url: 'https://center.hzau.edu.cn/info/1018/3371.htm',
  ),
  GuideTopic(
    '心理咨询预约',
    '生活入门',
    '学校心理健康教育中心的预约方式与联系方式',
    '心理咨询 心理健康 预约 狮山心灵通',
    '心理健康教育中心 · 2024-09-02 发布',
    ServiceEntry.contacts,
    url: 'https://pecc.hzau.edu.cn/info/1081/3241.htm',
  ),
  GuideTopic(
    '校医院联系方式',
    '生活入门',
    '校医院各科室电话与医院地址',
    '校医院 医疗 看病 门诊 急诊 电话',
    '华中农业大学医院',
    ServiceEntry.contacts,
    url: 'https://hospital.hzau.edu.cn/yygk/bgdh.htm',
  ),

  GuideTopic(
    '环湖跑规定（2026—2027 第一学期）',
    '校园资源',
    '本学期环湖跑时间、计次、免跑及违规规定',
    '南湖跑 环湖跑 课外锻炼 跑步 免跑 规则',
    '体育部 · 2026—2027 第一学期',
    ServiceEntry.contacts,
    url: 'https://sport.hzau.edu.cn/info/1102/9728.htm',
  ),
  GuideTopic(
    '学校开票信息',
    '学习办事',
    '在财务与资产管理部网站查找学校开票信息',
    '发票 抬头 税号 纳税人 开票 财务',
    '财务与资产管理部',
    ServiceEntry.contacts,
    url: 'https://cwb.hzau.edu.cn/',
  ),
  GuideTopic(
    '2026 年下半年体质测试',
    '校园资源',
    '学校体育部体质测试通知，具体安排以官方通知为准',
    '体测 体质测试 体质健康 预约 免测 补测',
    '体育部 · 2026 年下半年',
    ServiceEntry.contacts,
    url: 'https://sport.hzau.edu.cn/info/1102/9998.htm',
  ),
];

const serviceAliases = <ServiceEntry, String>{
  ServiceEntry.power: '宿舍没电 电费 购电 断电 余额',
  ServiceEntry.repair: '宿舍没电 漏水 断电 灯坏了 空调 维修',
  ServiceEntry.library: '借书 找书 图书馆 查书',
  ServiceEntry.borrowing: '还书 续借 到期 借书 图书馆 文献 电子资源',
  ServiceEntry.guides: '补考 缓考 学分认定 选课 学籍 转专业',
  ServiceEntry.contacts: '断网 校园网 电话 找谁 联系方式',
  ServiceEntry.bus: '校园交通 观光车 校巴 校车 坐车 公交 实时校车 智慧校巴 车辆位置',
  ServiceEntry.calendar: '放假 开学 作息',
};
