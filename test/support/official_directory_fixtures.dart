import 'dart:convert';

import 'package:http/http.dart' as http;

http.Response htmlResponse(String body) => http.Response.bytes(
  utf8.encode(body),
  200,
  headers: {'content-type': 'text/html; charset=utf-8'},
);

http.Response roster(int count) => htmlResponse('''
  <title>华中农业大学学生社团2025年度审查结果公示</title>
  <table><tr><td>序号</td><td>社团名称</td><td>分数</td><td>等级</td></tr>
  ${List.generate(count, (i) => '<tr><td>${i + 1}</td><td>读书社${i + 1}</td><td>90</td><td>A</td></tr>').join()}
  <tr><td>${count + 1}</td><td>示例注销社团</td><td>0</td><td>拟注销</td></tr>
  </table>
''');

http.Response cataloguePage(int page, List<String> ids, {bool more = false}) {
  final start = (page - 1) * 10 + 1;
  final end = more ? page * 10 : start + ids.length - 1;
  return htmlResponse('''
    <div>记录 $start - $end of ${more ? end + 10 : end}</div>
    ${ids.map((id) => '''
      <table class="items"><tr><td>
      <div class="itemtitle"><a href="/F/?func=full-set-set&amp;set_number=1&amp;set_entry=$id">图书$id</a></div>
      <table><tr><td class="label1">作者：</td><td>测试作者</td>
      <td class="label1">出版社：</td><td>测试出版社</td></tr></table>
      <div class="libs"><a href="/F/?func=item-global&amp;doc_library=HZA01&amp;doc_number=$id">馆藏</a></div>
      </td></tr></table>
    ''').join()}
    ${more ? '<a href="/F/?func=short-jump&amp;jump=${end + 1}">下一页</a>' : ''}
  ''');
}

http.Response bookDetail() => htmlResponse('''
  <table><tr><td id="bold">题名</td><td>图书1详情</td></tr>
  <tr><td id="bold">ISBN</td><td>001</td></tr>
  <tr><td id="bold">摘要</td><td>图书简介 &amp; 内容</td></tr></table>
''');

http.Response holdings() => htmlResponse('''
  <table><tr><th>馆藏地</th><th>索书号</th><th>单册状态</th><th>应还日期</th><th>条码</th></tr>
  <tr><td>密集书库</td><td>Q94/1</td><td>已借出</td><td></td><td>0001</td></tr></table>
''');
