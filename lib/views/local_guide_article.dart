import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html;

import '../controllers/guide_controller.dart';
import 'official_links.dart';

class LocalGuideArticle extends StatelessWidget {
  const LocalGuideArticle({super.key});
  @override
  Widget build(BuildContext context) {
    final blocks = html
        .parseFragment(aiCampusGuide.html)
        .querySelectorAll('h2,p');
    const links = {
      '人工智能广场首页': 'https://ai.hzau.edu.cn/',
      '狮小耘官方介绍': 'https://ai.hzau.edu.cn/info/1121/1261.htm',
      '打开狮小耘网页版': 'https://agent.hzau.edu.cn/ui/chat/cf87e77fd0462223',
      '开放平台官方介绍': 'https://ai.hzau.edu.cn/kfpt.htm',
      '打开狮耘开放平台': 'https://agent.hzau.edu.cn/',
    };
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '${aiCampusGuide.author}\n${aiCampusGuide.time}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        for (final block in blocks)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SelectableText(
              block.text,
              style: block.localName == 'h2'
                  ? Theme.of(context).textTheme.titleMedium
                  : Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(height: 1.7),
            ),
          ),
        for (final entry in links.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              onPressed: () => openOfficialLink(context, entry.value),
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text(entry.key),
            ),
          ),
        const Text('指南可离线阅读；访问官方平台需要网络，部分功能需要学校账号登录。'),
      ],
    );
  }
}
