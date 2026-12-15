import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/campus_card.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import 'official_links.dart';

enum CampusCardSection {
  portals('办理与入口', Icons.open_in_browser_rounded),
  emergency('挂失与补卡', Icons.report_problem_outlined),
  points('校内网点', Icons.place_outlined),
  troubleshoot('排查与密码', Icons.help_outline_rounded);

  final String label;
  final IconData icon;
  const CampusCardSection(this.label, this.icon);
}

/// 华农校园卡服务中心：集中提供官方直达入口、24 小时紧急挂失、校内网点检索与 2026 常见故障排查。
class CampusCardScreen extends StatefulWidget {
  final DateTime Function()? now;

  const CampusCardScreen({super.key, this.now});

  @override
  State<CampusCardScreen> createState() => _CampusCardScreenState();
}

class _CampusCardScreenState extends State<CampusCardScreen> {
  CampusCardSection _section = CampusCardSection.portals;
  CardPointCategory _pointCategory = CardPointCategory.all;
  CardTroubleTopic _troubleTopic = CardTroubleTopic.all;
  final _tabsKey = GlobalKey();
  final _pointSearch = TextEditingController();
  final _troubleSearch = TextEditingController();

  @override
  void dispose() {
    _pointSearch.dispose();
    _troubleSearch.dispose();
    super.dispose();
  }

  Future<void> _copy(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已复制$label'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _switchSection(CampusCardSection section, {bool resetScroll = false}) {
    setState(() => _section = section);
    if (!resetScroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _tabsKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, alignment: 0.0, duration: Duration.zero);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currentTime = (widget.now ?? DateTime.now)();
    final timeStatus = evaluateCardTimeStatus(currentTime);

    return Scaffold(
      appBar: AppBar(title: const Text('校园卡')),
      body: SafeArea(
        top: false,
        child: ContentWidth(
          maxWidth: 1000,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeroCard(context, cs, timeStatus),
                const SizedBox(height: 16),
                Wrap(
                  key: _tabsKey,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in CampusCardSection.values)
                      ChoiceChip(
                        avatar: Icon(s.icon, size: 18),
                        showCheckmark: false,
                        label: Text(s.label),
                        selected: _section == s,
                        onSelected: (_) => _switchSection(s),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                switch (_section) {
                  CampusCardSection.portals => _buildPortalsSection(
                    context,
                    cs,
                  ),
                  CampusCardSection.emergency => _buildEmergencySection(
                    context,
                    cs,
                  ),
                  CampusCardSection.points => _buildPointsSection(context, cs),
                  CampusCardSection.troubleshoot => _buildTroubleshootSection(
                    context,
                    cs,
                  ),
                },
                const SizedBox(height: 20),
                Text(
                  '官方网页在系统浏览器打开，登录态由学校系统管理；本客户端不收集身份证号或校园卡密码，不模拟统一身份认证抓取个人数据。资料核对于 $campusCardDocDate。',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    ColorScheme cs,
    CardTimeStatus timeStatus,
  ) {
    final tt = Theme.of(context).textTheme;
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusPill(
                timeStatus.windowLabel,
                tone: timeStatus.isOnline ? Tone.secondary : Tone.tertiary,
              ),
              StatusPill(timeStatus.mealLabel, tone: Tone.surface),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '校园卡服务中心',
            style: tt.headlineSmall?.copyWith(
              color: cs.onPrimaryContainer,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '余额、交易流水与虚拟卡码由学校官方系统托管，本客户端不虚构账单数据。可在此直达官方可达入口，或离线办理挂失指引、网点定位与报错排查。',
            style: tt.bodyMedium?.copyWith(
              color: cs.onPrimaryContainer,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            timeStatus.detail,
            style: tt.bodySmall?.copyWith(
              color: cs.onPrimaryContainer.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _switchSection(CampusCardSection.emergency),
                icon: const Icon(Icons.phone_in_talk_rounded),
                label: const Text('24h 紧急挂失'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => openOfficialLink(context, campusCardPortalUrl),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('打开信息门户'),
              ),
              OutlinedButton.icon(
                onPressed: () => _copy(campusCardAlipayApplet, '支付宝小程序名「慧新云校」'),
                icon: const Icon(Icons.copy_rounded),
                label: const Text('复制「慧新云校」'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNoticeBanner(ColorScheme cs, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: cs.onTertiaryContainer, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: cs.onTertiaryContainer,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortalCards(
    BuildContext context,
    ColorScheme cs,
    List<CardPortalLink> links,
  ) {
    final tt = Theme.of(context).textTheme;
    return Column(
      children: [
        for (final entry in links.asMap().entries)
          SegmentItem(
            index: entry.key,
            count: links.length,
            onClick: () => openOfficialLink(context, entry.value.url),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      entry.value.title,
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    StatusPill(
                      entry.value.badge,
                      tone: entry.value.requiresCampusNet
                          ? Tone.tertiary
                          : Tone.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  entry.value.subtitle,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPortalsSection(BuildContext context, ColorScheme cs) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('官网在线入口', '按网络环境选择'),
        TextButton(
          onPressed: () => openOfficialLink(
            context,
            'https://center.hzau.edu.cn/info/1019/1261.htm',
          ),
          child: const Text('校园卡官方用户手册'),
        ),
        _buildPortalCards(context, cs, campusCardPortalLinks),
        const SizedBox(height: 16),
        const SectionHeader('移动端充值与虚拟卡码', '日常高频'),
        SegmentItem(
          index: 0,
          count: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '支付宝小程序：$campusCardAlipayApplet',
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const StatusPill('充值约 5 分钟到账', tone: Tone.secondary),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '2025-11-18 起支付宝充值已从旧版「校园派」改为「$campusCardAlipayApplet」。卡账户与电子账户已合并，充值后无需手动圈存；若扣款但充值失败，约 5 个工作日退回支付宝。',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        _copy(campusCardAlipayApplet, '小程序名「慧新云校」'),
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('复制小程序名称'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      _troubleTopic = CardTroubleTopic.alipay;
                      _troubleSearch.clear();
                      _switchSection(
                        CampusCardSection.troubleshoot,
                        resetScroll: true,
                      );
                    },
                    icon: const Icon(Icons.build_circle_outlined),
                    label: const Text('代充/越权故障排查'),
                  ),
                ],
              ),
            ],
          ),
        ),
        SegmentItem(
          index: 1,
          count: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '官方企业微信（校园卡二维码）',
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const StatusPill('虚拟卡码 / 挂失 / 查流水', tone: Tone.primary),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '操作路径：$campusCardWeComPath。校内 POS 机支持实体卡、校园卡二维码、微信、支付宝及云闪付等多种聚合支付方式。',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => _copy(campusCardWeComPath, '企业微信路径'),
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('复制操作路径'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        openOfficialLink(context, campusCardWeComGuideUrl),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('企业微信加入说明'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SectionHeader('官方文档原文', '信息技术中心'),
        _buildPortalCards(context, cs, campusCardDocLinks),
      ],
    );
  }

  Widget _buildEmergencySection(BuildContext context, ColorScheme cs) {
    final tt = Theme.of(context).textTheme;
    const lossWays = [
      (
        '1. 24 小时语音电话挂失（最快）',
        '拨打 027-87671141 或 027-87671142，输入学（工）号/人员编号和校园卡密码按提示操作；5 分钟内全校联网终端生效。',
      ),
      ('2. 官方企业微信自助挂失', '打开「华中农业大学」企业微信 → 工作台 → 校园卡业务即可线上办理挂失或后续解挂。'),
      ('3. 校内圈存机自助挂失', '凭学（工）号或校园卡账号（卡面右下角）可在任意圈存机直接办理挂失；补卡前若找回可同机解挂。'),
      (
        '4. 校园卡网上服务大厅 / 信息中心 2 楼人工挂失',
        '校园网/VPN 下登录 ykt.hzau.edu.cn，或携有效身份证件至信息技术中心 2 楼信息服务大厅柜面办理。',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildNoticeBanner(
          cs,
          Icons.warning_amber_rounded,
          '卡片遗失请先立即挂失（5 分钟全校生效）。若需自助补办学生卡：务必携带身份证、卡内余额须大于 15 元工本费，且已挂失的卡必须先解挂再补卡；门禁、南湖跑、图书馆与教室多媒体通常需 24 小时后生效。',
        ),
        const SizedBox(height: 16),
        const SectionHeader('24 小时及官方服务热线', '点击直达系统拨号盘'),
        for (final entry in campusCardContacts.asMap().entries)
          SegmentItem(
            index: entry.key,
            count: campusCardContacts.length,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      entry.value.title,
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    StatusPill(entry.value.hours, tone: Tone.surface),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  entry.value.phone,
                  style: tt.titleMedium?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  entry.value.detail,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          dialOfficialPhone(context, entry.value.phone),
                      icon: const Icon(Icons.call_rounded),
                      label: Text('拨打 ${entry.value.phone}'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _copy(entry.value.phone, '号码'),
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('复制号码'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        const SectionHeader('挂失与补办流程', '5 分钟生效 · 15 元/张'),
        for (final entry in lossWays.asMap().entries)
          SegmentItem(
            index: entry.key,
            count: lossWays.length,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.value.$1,
                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  entry.value.$2,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: () {
                _pointCategory = CardPointCategory.reissuance;
                _pointSearch.clear();
                _switchSection(CampusCardSection.points, resetScroll: true);
              },
              icon: const Icon(Icons.place_rounded),
              label: const Text('查看 3 处补卡一体机位置'),
            ),
            OutlinedButton.icon(
              onPressed: () => openOfficialLink(context, campusCardWebHallUrl),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('网上服务大厅（需校园网/VPN）'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSearchField({
    required TextEditingController controller,
    required String hintText,
    required String clearTooltip,
  }) {
    return SearchBar(
      controller: controller,
      hintText: hintText,
      leading: const Icon(Icons.search_rounded),
      trailing: [
        if (controller.text.isNotEmpty)
          IconButton(
            tooltip: clearTooltip,
            onPressed: () => setState(controller.clear),
            icon: const Icon(Icons.close_rounded),
          ),
      ],
      elevation: const WidgetStatePropertyAll(0),
      constraints: const BoxConstraints(minHeight: 48),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _buildPointsSection(BuildContext context, ColorScheme cs) {
    final tt = Theme.of(context).textTheme;
    final query = _pointSearch.text;
    final items = campusCardPoints
        .where((point) => point.matches(query, _pointCategory))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildNoticeBanner(
          cs,
          Icons.info_outline_rounded,
          '2026 年手册公布：圈存机共 8 台（支持无磁无密：免带银行卡，放入校园卡输入消费密码即可圈存），圈存补卡一体机共 3 处，现金充值点 2 处（竹苑/西苑食堂）。',
        ),
        const SizedBox(height: 12),
        _buildSearchField(
          controller: _pointSearch,
          hintText: '搜索地点或业务，如 荟园、桃园、补卡、延毕',
          clearTooltip: '清除地点搜索',
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final cat in CardPointCategory.values)
              ChoiceChip(
                label: Text(cat.label),
                selected: _pointCategory == cat,
                onSelected: (_) => setState(() => _pointCategory = cat),
              ),
          ],
        ),
        const SizedBox(height: 14),
        SectionHeader('匹配网点与终端', '${items.length} 处'),
        if (items.isEmpty)
          const EmptyState(
            icon: Icons.place_outlined,
            title: '没有匹配的校园卡网点',
            subtitle: '尝试清空搜索词或切换到「全部」分类查看所有圈存机、补卡机与人工大厅。',
          )
        else
          for (final entry in items.asMap().entries)
            SegmentItem(
              index: entry.key,
              count: items.length,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        entry.value.name,
                        style: tt.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      StatusPill(entry.value.countLabel, tone: Tone.secondary),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('可办业务：${entry.value.services}', style: tt.bodySmall),
                  const SizedBox(height: 4),
                  Text(
                    '提示：${entry.value.note}',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _buildTroubleshootSection(BuildContext context, ColorScheme cs) {
    final tt = Theme.of(context).textTheme;
    final query = _troubleSearch.text;
    final items = campusCardTroubles
        .where((item) => item.matches(query, _troubleTopic))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSearchField(
          controller: _troubleSearch,
          hintText: '搜索报错或关键词，如 Loc、brla、越权、无效卡、初始密码',
          clearTooltip: '清除故障搜索',
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final topic in CardTroubleTopic.values)
              ChoiceChip(
                label: Text(topic.label),
                selected: _troubleTopic == topic,
                onSelected: (_) => setState(() => _troubleTopic = topic),
              ),
          ],
        ),
        const SizedBox(height: 14),
        SectionHeader('常见问题与规则速查', '${items.length} 条'),
        if (items.isEmpty)
          const EmptyState(
            icon: Icons.help_outline_rounded,
            title: '没有找到相关说明',
            subtitle: '可更换关键词（如 Loc、brla、慧新云校、24小时），或拨打信息服务大厅 027-87671181 咨询。',
          )
        else
          for (final entry in items.asMap().entries)
            SegmentItem(
              index: entry.key,
              count: items.length,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        entry.value.title,
                        style: tt.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      StatusPill(entry.value.topic.label, tone: Tone.surface),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '现象：${entry.value.symptom}',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    '处理：${entry.value.solution}',
                    style: tt.bodyMedium,
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
