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
        const Text('宿舍报修通过学校官方渠道提交和跟进。'),
        const SizedBox(height: 12),
        const ServiceField('企业微信操作路径', '企业微信 → 工作台 → 公寓服务 → 学生报修'),
        copy('企业微信 → 工作台 → 公寓服务 → 学生报修'),
        const ServiceField(
          '当前接入方式',
          '本客户端提供官方办理指引，尚未接入工单提交和进度查询。请在学校官方页面填写寝室、联系方式和故障信息。',
        ),
        link('查看官方公寓服务与报修说明', 'https://hq.hzau.edu.cn/info/1018/7952.htm'),
        const ServiceField(
          '其他后勤服务',
          '学校信息服务指南列有智慧后勤入口；本次 HTTPS 连接检查未通过，先通过企业微信进入官方后勤服务。',
        ),
        link('查看学校信息服务指南', 'https://center.hzau.edu.cn/info/1018/3371.htm'),
      ],
      OfficialServiceKind.contacts => <Widget>[
        const Text('按事项找到负责部门。联系方式、办公地点和办理材料请以官方最新页面为准。'),
        const SizedBox(height: 16),
        const ServiceField(
          '学籍、学历学位与学生资助',
          '学生事务中心，学生综合服务楼。官方页面按职责列出办公地址、电话与邮箱。',
        ),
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
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 16),
              ...children,
              const SizedBox(height: 16),
              const Text('官方链接在系统浏览器打开，登录状态由官方页面管理。本客户端不会读取浏览器密码或自动提交个人办理事项。'),
            ],
          ),
        ),
      ),
    );
  }
}
