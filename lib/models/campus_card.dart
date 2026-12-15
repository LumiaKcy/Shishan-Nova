/// 校园卡服务中心的核定离线资料、时间窗口规则与筛选逻辑。
///
/// 数据核对自华中农业大学信息技术中心公开文档：
/// - 《校园卡用户手册（2026 年）》（2026-07-10，info/1019/1261.htm）
/// - 《信息服务实用问答 Q&A（二）》（2026-06-24，info/1072/3891.htm）
/// - 移动服务平台公开配置（ydfwwx.hzau.edu.cn/berserker-app/frontInfo）
library;

const campusCardDocDate = '2026-07-10';
const campusCardWeComPath = '华中农业大学企业微信 → 工作台 → 校园卡业务';
const campusCardAlipayApplet = '慧新云校';
const campusCardPortalUrl = 'https://portal-paas.hzau.edu.cn/';
const campusCardWebHallUrl = 'https://ykt.hzau.edu.cn/';
const campusCardVpnUrl = 'https://vpn.hzau.edu.cn/';
const campusCardGuideTopicUrl = 'https://center.hzau.edu.cn/fwzn/xykfw.htm';
const campusCardManualUrl = 'https://center.hzau.edu.cn/info/1019/1261.htm';
const campusCardVpnGuideUrl = 'https://center.hzau.edu.cn/info/1072/1666.htm';
const campusCardWeComGuideUrl = 'https://center.hzau.edu.cn/info/1072/2835.htm';
const campusCardQaUrl = 'https://center.hzau.edu.cn/info/1072/3891.htm';

const campusCardServiceStartMinutes = 90; // 01:30
const campusCardServiceEndMinutes = 23 * 60; // 23:00

enum CardServiceWindow { online, overnightMaintenance }

class CardTimeStatus {
  final CardServiceWindow window;
  final String mealLabel;
  final String windowLabel;
  final String detail;

  const CardTimeStatus({
    required this.window,
    required this.mealLabel,
    required this.windowLabel,
    required this.detail,
  });

  bool get isOnline => window == CardServiceWindow.online;
}

/// 按学校公开一卡通配置（01:30–23:00 线上受理、四段餐次划分）结合本机时间给出提示。
CardTimeStatus evaluateCardTimeStatus(DateTime localNow) {
  final minutes = localNow.hour * 60 + localNow.minute;
  final online =
      minutes >= campusCardServiceStartMinutes &&
      minutes < campusCardServiceEndMinutes;

  final String mealLabel;
  if (localNow.hour < 10) {
    mealLabel = '早餐时段 00:00–09:59';
  } else if (localNow.hour < 16) {
    mealLabel = '午餐时段 10:00–15:59';
  } else if (localNow.hour < 21) {
    mealLabel = '晚餐时段 16:00–20:59';
  } else {
    mealLabel = '夜宵时段 21:00–23:59';
  }

  return online
      ? CardTimeStatus(
          window: CardServiceWindow.online,
          mealLabel: mealLabel,
          windowLabel: '线上服务时段 01:30–23:00',
          detail: '按本机时间显示，当前处于一卡通线上业务受理时段；24 小时语音挂失全天可用。',
        )
      : CardTimeStatus(
          window: CardServiceWindow.overnightMaintenance,
          mealLabel: mealLabel,
          windowLabel: '夜间维护时段 23:00–01:30',
          detail: '按本机时间显示，线上充值/查询窗口通常暂停；实体卡与虚拟码仍支持脱机 POS 消费，电话语音可全天挂失。',
        );
}

enum CardPointCategory {
  all('全部'),
  kiosk('圈存机 (8)'),
  reissuance('补卡一体机 (3)'),
  cash('现金充值 (2)'),
  counter('人工大厅');

  final String label;
  const CardPointCategory(this.label);
}

class CardPoint {
  final String name;
  final String countLabel;
  final String services;
  final String note;
  final CardPointCategory category;

  const CardPoint({
    required this.name,
    required this.countLabel,
    required this.services,
    required this.note,
    required this.category,
  });

  bool matches(String query, CardPointCategory filter) {
    if (filter != CardPointCategory.all && category != filter) return false;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        services.toLowerCase().contains(q) ||
        note.toLowerCase().contains(q);
  }
}

const campusCardPoints = <CardPoint>[
  CardPoint(
    name: '信息技术中心 2 楼信息服务大厅',
    countLabel: '服务大厅 · 圈存机 1 台 + 补卡一体机',
    services: '新开户、人工补办/换卡（15 元工本费）、解冻（Loc）、卡片延期、澡堂异常退费核流水、无磁无密圈存',
    note: '位于博物馆南边 2 楼；校园卡疑难及解冻、退费需本人带有效证件到人工窗口处理。',
    category: CardPointCategory.counter,
  ),
  CardPoint(
    name: '桃园食堂 1 楼（圈存补卡一体机）',
    countLabel: '补卡一体机 1 处',
    services: '学生卡自助补办、查询、改密、无磁无密圈存',
    note: '须持本人身份证；卡内余额须大于 15 元工本费，若已挂失须先解挂。',
    category: CardPointCategory.reissuance,
  ),
  CardPoint(
    name: '学生综合服务大厅 1 楼（圈存补卡一体机）',
    countLabel: '补卡一体机 1 处',
    services: '学生卡自助补办、查询、改密、无磁无密圈存',
    note: '仅支持学生卡自助补卡；补卡后余额即时转移，门禁与南湖跑等约需 24 小时同步。',
    category: CardPointCategory.reissuance,
  ),
  CardPoint(
    name: '信息技术中心 2 楼信息服务大厅（圈存补卡一体机）',
    countLabel: '补卡一体机 1 处',
    services: '学生卡自助补办、修改查询/消费密码、修改免密限额',
    note: '紧邻人工信息服务大厅，非学生卡或身份证无法识别时可直接转人工窗口。',
    category: CardPointCategory.reissuance,
  ),
  CardPoint(
    name: '荟园食堂',
    countLabel: '圈存机 2 台',
    services: '无磁无密银行卡转账圈存、挂失/解挂、改密码、改免密限额、延毕卡片更新',
    note: '免带银行卡，放入校园卡输入消费密码即可圈存；提示交易完成后再取卡。',
    category: CardPointCategory.kiosk,
  ),
  CardPoint(
    name: '桃园食堂',
    countLabel: '圈存机 1 台',
    services: '无磁无密银行卡转账圈存、挂失/解挂、改密码、改免密限额、延毕卡片更新',
    note: '插卡口在小键盘左下侧，只需平稳放入感应口，等待屏幕提示结束再取走。',
    category: CardPointCategory.kiosk,
  ),
  CardPoint(
    name: '橘园食堂',
    countLabel: '圈存机 1 台',
    services: '无磁无密银行卡转账圈存、挂失/解挂、改密码、改免密限额、延毕卡片更新',
    note: '支持延毕学生持卡在「综合业务 — 卡片更新」延长卡片有效期。',
    category: CardPointCategory.kiosk,
  ),
  CardPoint(
    name: '竹苑食堂',
    countLabel: '圈存机 1 台',
    services: '无磁无密银行卡转账圈存、挂失/解挂、改密码、改免密限额',
    note: '竹苑食堂同时设有现金充值点。',
    category: CardPointCategory.kiosk,
  ),
  CardPoint(
    name: '西苑食堂',
    countLabel: '圈存机 1 台',
    services: '无磁无密银行卡转账圈存、挂失/解挂、改密码、改免密限额',
    note: '西苑食堂同时设有现金充值点。',
    category: CardPointCategory.kiosk,
  ),
  CardPoint(
    name: '离退休活动中心',
    countLabel: '圈存机 1 台',
    services: '无磁无密银行卡转账圈存、挂失/解挂、改密码、改免密限额',
    note: '触屏或按键即可唤醒黑屏休眠的圈存机；操作完成请确认退出界面后再离开。',
    category: CardPointCategory.kiosk,
  ),
  CardPoint(
    name: '信息技术中心 2 楼大厅（圈存机）',
    countLabel: '圈存机 1 台',
    services: '无磁无密银行卡转账圈存、挂失/解挂、改密码、改免密限额、延毕更新',
    note: '与服务大厅补卡机、人工窗口同楼层。',
    category: CardPointCategory.kiosk,
  ),
  CardPoint(
    name: '竹苑食堂现金充值点',
    countLabel: '现金充值 1 处',
    services: '校园卡账户人工现金充值',
    note: '适合未绑定网银、支付宝或临时使用现金充值的师生。',
    category: CardPointCategory.cash,
  ),
  CardPoint(
    name: '西苑食堂现金充值点',
    countLabel: '现金充值 1 处',
    services: '校园卡账户人工现金充值',
    note: '充入后直接写入合并账户，无需再次手动圈存。',
    category: CardPointCategory.cash,
  ),
];

enum CardTroubleTopic {
  all('全部'),
  waterControl('控水器与洗浴'),
  alipay('慧新云校与充值'),
  cardStatus('无效卡与补卡同步'),
  security('密码与免密限额');

  final String label;
  const CardTroubleTopic(this.label);
}

class CardTroubleItem {
  final String title;
  final String symptom;
  final String solution;
  final CardTroubleTopic topic;
  final List<String> keywords;

  const CardTroubleItem({
    required this.title,
    required this.symptom,
    required this.solution,
    required this.topic,
    this.keywords = const [],
  });

  bool matches(String query, CardTroubleTopic filter) {
    if (filter != CardTroubleTopic.all && topic != filter) return false;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        symptom.toLowerCase().contains(q) ||
        solution.toLowerCase().contains(q) ||
        keywords.any((k) => k.toLowerCase().contains(q));
  }
}

const campusCardTroubles = <CardTroubleItem>[
  CardTroubleItem(
    title: '控水器显示 Loc',
    symptom: '洗澡贴卡时控水器屏幕显示 Loc，提示卡片已被冻结。',
    solution: '通常因刷卡过快或脱机消费异常触发锁卡，请携带本人有效身份证件和校园卡前往信息技术中心 2 楼信息服务大厅人工解冻。',
    topic: CardTroubleTopic.waterControl,
    keywords: ['loc', '冻结', '锁卡', '洗澡'],
  ),
  CardTroubleItem(
    title: '控水器显示 brla',
    symptom: '贴卡时提示 brla，无法预扣费出水。',
    solution: '表示校园卡余额不足 5 元预扣费门槛。请通过支付宝「慧新云校」或圈存机充值，再到控水器贴卡领取补助后即可正常使用。',
    topic: CardTroubleTopic.waterControl,
    keywords: ['brla', '余额不足', '预扣费', '补助', '5元'],
  ),
  CardTroubleItem(
    title: '控水器上方出现红色感叹号',
    symptom: '机器指示异常，反复贴卡均无响应。',
    solution: '说明该控水器硬件存在故障，请换一台正常机器并使用企业微信或前往学生综合服务大厅宿管中心报修。',
    topic: CardTroubleTopic.waterControl,
    keywords: ['红感叹号', '红色感叹号', '报修', '宿管', '故障'],
  ),
  CardTroubleItem(
    title: '洗澡觉得多扣费 / 需退费',
    symptom: '疑似某笔或某段时间洗浴消费金额异常。',
    solution: '先前往宿管中心填写退款申请表，再前往信息技术中心 2 楼信息服务大厅核验流水并办理退费。',
    topic: CardTroubleTopic.waterControl,
    keywords: ['退款', '退费', '多扣', '扣费', '流水'],
  ),
  CardTroubleItem(
    title: '支付宝「慧新云校」打不开或提示「越权操作」',
    symptom: '2025-11-18 起支付宝充值已从旧版「校园派」变更，部分用户重进小程序时报错或白屏。',
    solution: '打开支付宝 → 我的 → 右上角齿轮「设置」→「通用」→「存储空间管理」→ 支付宝缓存「管理」→ 勾选「小程序」「其他」「视频」并清理，随后重新搜索「慧新云校」绑定身份即可。',
    topic: CardTroubleTopic.alipay,
    keywords: ['越权操作', '慧新云校', '校园派', '支付宝', '缓存', '白屏'],
  ),
  CardTroubleItem(
    title: '「慧新云校」代人充值点不动「立即充值」',
    symptom: '替同学充值输入学工号后，「立即充值」按钮无响应。',
    solution:
        '输入对方学工号后，必须先点击输入框右上角的「放大镜」检索并核对姓名信息，再点击「立即充值」。充错账号无法撤回，支付前请反复核对学号与姓名。',
    topic: CardTroubleTopic.alipay,
    keywords: ['代人充值', '立即充值', '放大镜', '充错'],
  ),
  CardTroubleItem(
    title: '充值后是否需要手动圈存 / 扣款失败怎么办',
    symptom: '不确定充的钱是否到账，或支付宝显示已扣款但充值失败。',
    solution: '卡账户与电子账户已合并，充值成功后 5 分钟内自动写入校园卡，无需再手动圈存。若偶发账户扣款但提示充值失败，失败款项会在约 5 个工作日退回原支付宝账户。',
    topic: CardTroubleTopic.alipay,
    keywords: ['圈存', '到账', '5分钟', '失败', '5个工作日', '退款'],
  ),
  CardTroubleItem(
    title: '刷卡提示「无效卡」或卡片过期',
    symptom: 'POS 机或门禁提示无效卡、卡已过期。',
    solution: '首先确认是否曾办理补卡而误拿旧卡（补卡后原卡立即作废）。若未换卡，多因有效期届满：延毕学生可持卡在圈存机选「综合业务 — 卡片更新」自助延期；其余情况需携带身份证与校园卡到信息技术中心 2 楼办理延期。',
    topic: CardTroubleTopic.cardStatus,
    keywords: ['无效卡', '过期', '延期', '延毕', '旧卡'],
  ),
  CardTroubleItem(
    title: '补卡后门禁、南湖跑、图书馆仍不能用',
    symptom: '新补的卡可以消费，但门禁打不开或南湖跑/图书馆不识别。',
    solution: '补卡后各业务系统同步通常需要 24 小时。若超过 24 小时仍无法刷卡，可能是脱机门禁尚未更新白名单：大门门禁联系保卫处门禁办公室，学院/楼栋实验室联系对应负责老师，宿舍门禁联系学生综合服务大厅宿管中心。',
    topic: CardTroubleTopic.cardStatus,
    keywords: ['补卡', '24小时', '门禁', '南湖跑', '环湖跑', '图书馆', '白名单'],
  ),
  CardTroubleItem(
    title: '免密消费限额（「一密一限」）默认是多少',
    symptom: '不知道消费多少钱需要输密码，或想调整免密上限。',
    solution: '实体校园卡默认单次免密限额 30 元，校园卡二维码（虚拟卡）默认 500 元；消费超限额需输入校园卡密码。可在圈存机、圈存补卡一体机或信息技术中心 2 楼修改限额。',
    topic: CardTroubleTopic.security,
    keywords: ['免密', '限额', '30元', '500元', '一密一限'],
  ),
  CardTroubleItem(
    title: '校园卡初始密码规则与改密建议',
    symptom: '忘记初始密码是多少，或不确定在哪里修改密码。',
    solution: '初始密码为本人身份证号或护照号的后 6 位（若身份证末位是字母，则去掉末位字母取最后 6 位）。可在圈存机、补卡机、信息中心 2 楼或企业微信/网上服务大厅修改；若丢失未改初密，他人可能用初密自助解挂，建议领卡后立即改密。',
    topic: CardTroubleTopic.security,
    keywords: ['初始密码', '密码', '身份证', '护照', '修改密码', '解挂'],
  ),
];

class CardContact {
  final String title;
  final String phone;
  final String detail;
  final String hours;

  const CardContact({
    required this.title,
    required this.phone,
    required this.detail,
    required this.hours,
  });
}

const campusCardContacts = <CardContact>[
  CardContact(
    title: '校园卡 24 小时自助服务热线（主线）',
    phone: '027-87671141',
    detail: '按语音提示自助办理挂失、查询余额、修改查询密码（需学工号/人员编号与校园卡密码）。',
    hours: '24 小时语音服务',
  ),
  CardContact(
    title: '校园卡 24 小时自助服务热线（备用）',
    phone: '027-87671142',
    detail: '与 87671141 功能相同，高峰期可交替拨打；挂失成功后 5 分钟内全校联网终端生效。',
    hours: '24 小时语音服务',
  ),
  CardContact(
    title: '信息服务大厅咨询电话',
    phone: '027-87671181',
    detail: '校园卡人工补换卡、解冻、延期及疑难退费核对咨询（信息技术中心博物馆南边 2 楼）。',
    hours: '办公时段人工受理',
  ),
  CardContact(
    title: '统一身份认证 / 企业微信绑定咨询',
    phone: '027-87280875',
    detail: '信息门户密码、统一身份激活、企业微信「华中农业大学」加入或换绑手机号、校外登录 403 核查。',
    hours: '办公时段人工受理',
  ),
  CardContact(
    title: '零信任 VPN（aTrust）技术支持',
    phone: '027-87284389',
    detail: '校外连接 aTrust 访问 ykt.hzau.edu.cn 等内网服务时的开通或隧道问题咨询。',
    hours: '信息技术中心',
  ),
];

class CardPortalLink {
  final String title;
  final String subtitle;
  final String url;
  final String badge;
  final bool requiresCampusNet;

  const CardPortalLink({
    required this.title,
    required this.subtitle,
    required this.url,
    required this.badge,
    this.requiresCampusNet = false,
  });
}

const campusCardPortalLinks = <CardPortalLink>[
  CardPortalLink(
    title: '打开华中农大信息门户',
    subtitle: '外网可直接访问，使用统一身份认证单点登录进入校内应用',
    url: campusCardPortalUrl,
    badge: '外网直达',
  ),
  CardPortalLink(
    title: '打开校园卡网上服务大厅',
    subtitle: 'ykt.hzau.edu.cn · 查询余额、流水、挂失解挂、改密；校外需先连 aTrust VPN',
    url: campusCardWebHallUrl,
    badge: '校园网 / VPN',
    requiresCampusNet: true,
  ),
  CardPortalLink(
    title: '打开零信任 VPN（aTrust）入口',
    subtitle: 'vpn.hzau.edu.cn · 校外打不开服务大厅时，先登录零信任客户端建立安全隧道',
    url: campusCardVpnUrl,
    badge: '校外接入',
  ),
];

const campusCardDocLinks = <CardPortalLink>[
  CardPortalLink(
    title: '《校园卡用户手册（2026 年）》',
    subtitle: '信息技术中心 2026-07-10 发布 · 涵盖分类、密码、充值、挂失、补办与网点全表',
    url: campusCardManualUrl,
    badge: '官方文档',
  ),
  CardPortalLink(
    title: '校园卡服务专题指南（全部 11 篇）',
    subtitle: '聚合支付、无磁无密圈存机、挂失补办费用标准等官方全文索引',
    url: campusCardGuideTopicUrl,
    badge: '官网索引',
  ),
  CardPortalLink(
    title: '《信息服务实用问答 Q&A（二）》',
    subtitle: '2026-06-24 发布 · 含慧新云校代充、「越权操作」清缓存、无效卡与 24h 门禁解答',
    url: campusCardQaUrl,
    badge: '2026 Q&A',
  ),
  CardPortalLink(
    title: '《“华中农业大学”企业微信加入说明》',
    subtitle: '企业微信工作台可出示校园卡二维码（虚拟卡）并办理挂失与查询',
    url: campusCardWeComGuideUrl,
    badge: '官方教程',
  ),
  CardPortalLink(
    title: '《新版 VPN（零信任）系统使用说明》',
    subtitle: 'aTrust 电脑端与手机端下载安装、申请开通和常见问题排除',
    url: campusCardVpnGuideUrl,
    badge: 'VPN 指南',
  ),
];
