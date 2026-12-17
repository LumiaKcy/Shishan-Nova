import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'adaptive_layout.dart';
import 'service_components.dart';
import 'official_links.dart';

enum OfficialServiceKind { borrowing, repair, contacts }

class OfficialServiceScreen extends StatelessWidget {
  final OfficialServiceKind kind;
  const OfficialServiceScreen({super.key, required this.kind});
  @override
  Widget build(BuildContext context) {
    final title = switch (kind) {
      OfficialServiceKind.borrowing => '我的借阅',
      OfficialServiceKind.repair => '宿舍报修',
      OfficialServiceKind.contacts => '办事联系',
    };
    Widget link(String label, String url) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: OutlinedButton.icon(
        onPressed: () => openOfficialLink(context, url),
        icon: const Icon(Icons.open_in_new_rounded),
        label: Text(label),
      ),
    );
    Widget copy(String text) => TextButton.icon(
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: text));
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('已复制')));
        }
      },
      icon: const Icon(Icons.copy_rounded),
      label: const Text('复制操作路径'),
    );
    final children = switch (kind) {
      OfficialServiceKind.borrowing => <Widget>[
        const ServiceField('查询在借图书', '打开首页的「图书馆」，点右上角「我的借阅」，即可查看在借册数和应还日期。'),
        const ServiceField('还书与续借', '请以图书馆登记的应还日期为准。续借请通过学校图书馆办理。'),
      ],
      OfficialServiceKind.repair => <Widget>[
        const ServiceField('企业微信操作路径', '企业微信 → 工作台 → 公寓服务 → 学生报修'),
        copy('企业微信 → 工作台 → 公寓服务 → 学生报修'),
        const ServiceField('提交工单', '应用内暂不能提交或查询工单，请在学校页面办理。'),
        link('查看官方公寓服务与报修说明', 'https://hq.hzau.edu.cn/info/1018/7952.htm'),
        const ServiceField('其他后勤服务', '请从企业微信进入。'),
        link('查看学校信息服务指南', 'https://center.hzau.edu.cn/info/1018/3371.htm'),
      ],
      OfficialServiceKind.contacts => <Widget>[
        const Text('联系方式和办理材料以学校页面为准。'),
        const SizedBox(height: 16),
        const ServiceField('学籍、学历学位与学生资助', '学生事务中心，学生综合服务楼。'),
        link(
          '学生事务中心联系方式',
          'https://bksy.hzau.edu.cn/jgsz/ywcs/xsswzx_zcyxjglzx_xszzglzx_.htm',
        ),
        const ServiceField('学分认定', '辅修、交流课程及其他学分认定流程和所需证明材料。'),
        link('官方学分认定指南', 'https://bksy.hzau.edu.cn/info/1055/3724.htm'),
        const ServiceField('校园网、校园卡与信息服务', '信息技术中心信息服务大厅及常见问题。'),
        link('官方信息服务指南', 'https://center.hzau.edu.cn/info/1018/3371.htm'),
        const ServiceField('宿舍维修与公寓事务', '企业微信公寓服务、报修流程和住宿服务说明。'),
        link('官方公寓服务须知', 'https://hq.hzau.edu.cn/info/1018/7952.htm'),
      ],
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        top: false,
        child: ContentWidth(
          maxWidth: 840,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: children,
          ),
        ),
      ),
    );
  }
}
