import 'school_account_screen.dart';
import '../services/school_portal.dart';

import 'package:flutter/material.dart';

import '../theme/theme.dart';

import '../controllers/campus_controller.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import '../app_info.dart';
import 'home_layout_screen.dart';

import 'schedule_widget_screen.dart';

class AccountScreen extends StatelessWidget {
  final CampusController controller;

  const AccountScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, controller.portal]),
    builder: (context, _) => _content(context),
  );
  Widget _content(BuildContext context) {
    final state = controller.state;
    final cs = Theme.of(context).colorScheme;
    // 平板走侧边导航栏，没有底栏，液态玻璃开关不显示。
    final isTablet =
        MediaQuery.sizeOf(context).shortestSide >= mediumWindowWidth;
    final themeCount = isTablet ? 3 : 4;
    final user = controller.accountUsername;

    final portalLabel = switch (controller.portal.phase) {
      PortalPhase.connected => '学校门户已连接',
      PortalPhase.checking => '正在确认登录状态…',
      PortalPhase.failed => '学校登录状态暂未确认',
      _ => '未连接',
    };
    final userDisplay = state.demo
        ? '演示访客'
        : (user != null
              ? (user.length > 4
                    ? '${user.substring(0, 2)}••••${user.substring(user.length - 2)}'
                    : user)
              : portalLabel);

    final userSub = state.demo
        ? '示例数据'
        : (user == null
              ? (controller.schoolPortalConnected ? '尚未读取资料' : '未连接学校账号')
              : '本机档案 · $portalLabel');

    return ListView(
      padding: withBottomInset(
        context,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      children: [
        // ─── Account Hero Card ───
        HeroCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: cs.onPrimaryContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(
                      Icons.person_rounded,
                      size: 32,
                      color: cs.primaryContainer,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userDisplay,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(userSub, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (!state.demo)
                FilledButton.icon(
                  onPressed:
                      state.busy ||
                          controller.portal.phase == PortalPhase.checking
                      ? null
                      : () => openSchoolAccount(context, controller),
                  icon: const Icon(Icons.school_rounded),
                  label: Text(
                    controller.portal.phase == PortalPhase.checking
                        ? '正在核验学校连接…'
                        : controller.schoolPortalConnected
                        ? '检查学校连接'
                        : '连接学校账号',
                  ),
                ),
              if (state.demo)
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    controller.leaveDemo();
                  },
                  child: const Text('退出演示'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ─── Theme & Wallpaper Customization ───
        const SectionHeader('界面与主题'),

        SegmentItem(
          index: 0,
          count: themeCount,
          onClick: () => openHomeLayout(context, controller),
          child: _ServiceRow(
            icon: Icons.swap_vert_rounded,
            title: '首页管理',
            desc: '常用入口与模块顺序',
          ),
        ),
        SegmentItem(
          index: 1,
          count: themeCount,
          onClick: () => openScheduleWidgets(context, controller),
          child: const _ServiceRow(
            icon: Icons.widgets_outlined,
            title: '桌面小部件',
            desc: '下一节课、今日课表',
          ),
        ),
        SegmentItem(
          index: 2,
          count: themeCount,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.palette_rounded, color: cs.onPrimaryContainer),
            ),
            title: const Text(
              '壁纸取色（动态色彩）',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text(
              'Android 12 及以上可用',
              style: TextStyle(fontSize: 12),
            ),
            value: controller.dynamicColorEnabled,
            onChanged: (val) => controller.toggleDynamicColor(val),
          ),
        ),
        if (!isTablet)
          SegmentItem(
            index: 3,
            count: themeCount,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.blur_on_rounded,
                  color: cs.onPrimaryContainer,
                ),
              ),
              title: const Text(
                '底栏液态玻璃',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('悬浮样式', style: TextStyle(fontSize: 12)),
              value: controller.glassNavBarEnabled,
              onChanged: (val) => controller.toggleGlassNavBar(val),
            ),
          ),
        const SizedBox(height: 20),

        // ─── Privacy & Security Promises ───
        const SectionHeader('隐私'),
        ...[
          const _PromiseItem(icon: Icons.key_rounded, title: '密码', desc: '不保存'),
          const _PromiseItem(
            icon: Icons.phone_android_rounded,
            title: '数据',
            desc: '只存在本机，退出账号时清除',
          ),
        ].asMap().entries.map(
          (e) => SegmentItem(index: e.key, count: 2, child: e.value),
        ),

        // ─── Logout Button ───
        if (!state.demo) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: cs.error,
              side: BorderSide(color: cs.error.withValues(alpha: 0.5)),
              minimumSize: const Size.fromHeight(50),
            ).copyWith(shape: AppTheme.buttonShape(16)),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('退出并清除数据？'),
                  content: const Text('将清除此应用内的学校登录状态、登录令牌、课表和成绩缓存。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: cs.error),
                      onPressed: () {
                        Navigator.of(context).pop(true);
                      },
                      child: const Text('确认退出'),
                    ),
                  ],
                ),
              );
              if (confirmed == true &&
                  context.mounted &&
                  !controller.state.busy) {
                Navigator.of(context).pop();
                controller.logout();
              }
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('退出账号并清除本机数据'),
          ),
        ],

        const SizedBox(height: 24),
        Text(
          '狮山日日新 $appVersion',
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _PromiseItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;

  const _PromiseItem({
    required this.icon,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: cs.onPrimaryContainer),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ServiceRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;
  const _ServiceRow({
    required this.icon,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: cs.secondaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: cs.onSecondaryContainer, size: 22),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
      ],
    );
  }
}
