import 'package:flutter/foundation.dart';

class Guide {
  final String name;

  final String html;
  final String author;
  final String time;

  const Guide({
    required this.name,

    this.html = '',
    this.author = '',
    this.time = '',
  });
}

const aiCampusGuide = Guide(
  name: '人工智能广场与狮小耘',

  author: '本客户端整理 · 来源：华农官方人工智能广场',
  time: '核对于 2026-11-14',
  html: '''<h2>智慧狮山人工智能广场</h2>
<p>学校 AI 应用与资源的统一入口，可浏览智能应用、开放平台和使用说明。</p>
<h2>狮小耘校园助手</h2>
<p>提供部分校园办事流程、学校制度及信息中心、研究生院等服务引导；可从学校信息门户或官方网页版使用。</p>
<h2>狮耘开放平台</h2>
<p>用于搭建智能体，官方介绍支持知识库检索、工作流和 MCP 工具调用。通过统一身份认证登录，实际权限以个人账号页面为准。</p>
<p>本页提供使用指南与官方入口，未将学校 AI 接入客户端，也不会自动上传个人课表、成绩或登录信息。模型和服务部署方式以学校说明为准。</p>''',
);

class GuideController extends ChangeNotifier {
  String query = '';
  Guide? selected;
  void updateQuery(String value) {
    query = value;
    notifyListeners();
  }

  void open(Guide guide) {
    selected = guide;
    notifyListeners();
  }

  void closeArticle() {
    selected = null;
    notifyListeners();
  }
}
