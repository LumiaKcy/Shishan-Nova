import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 课程名里出现任一关键词就用对应图标。靠前的规则优先，所以把更具体的放前面
/// （「大学物理实验」算实验，「体育经济学」算体育）。
const _rules = <(List<String>, IconData)>[
  (['实验', '实训', '实习', '实践'], Icons.science_rounded),
  (
    [
      '体育',
      '篮球',
      '足球',
      '排球',
      '羽毛球',
      '乒乓',
      '网球',
      '游泳',
      '武术',
      '太极',
      '健美',
      '瑜伽',
      '田径',
      '体能',
    ],
    Icons.directions_run_rounded,
  ),
  (['军事', '军训', '国防'], Icons.shield_rounded),
  (
    ['思想', '马克思', '毛泽东', '习近平', '政治', '形势与政策', '道德', '法治', '近现代史', '党史'],
    Icons.account_balance_rounded,
  ),
  (
    ['英语', '外语', '日语', '俄语', '法语', '德语', '翻译', '口语', '听力'],
    Icons.translate_rounded,
  ),
  (
    ['数学', '代数', '微积分', '概率', '统计', '几何', '数理', '运筹', '离散'],
    Icons.functions_rounded,
  ),
  (
    [
      '计算机',
      '程序',
      '编程',
      '算法',
      '数据',
      '软件',
      '人工智能',
      '机器学习',
      '网络',
      'Python',
      'Java',
      'C语言',
      'C++',
    ],
    Icons.code_rounded,
  ),
  (['电路', '电子', '电工', '信号', '单片机', '自动控制'], Icons.memory_rounded),
  (['物理', '力学', '光学', '热学', '电磁'], Icons.electric_bolt_rounded),
  (['化学', '生化'], Icons.biotech_rounded),
  (['动物', '畜牧', '兽医', '水产', '家禽', '昆虫'], Icons.pets_rounded),
  (
    [
      '植物',
      '作物',
      '园艺',
      '园林',
      '林学',
      '农学',
      '农业',
      '种子',
      '育种',
      '茶学',
      '果树',
      '蔬菜',
      '花卉',
    ],
    Icons.grass_rounded,
  ),
  (['生物', '遗传', '细胞', '微生物', '基因', '分子', '生理'], Icons.coronavirus_rounded),
  (['食品', '营养', '烹饪'], Icons.restaurant_rounded),
  (['环境', '生态', '资源', '气象'], Icons.eco_rounded),
  (['地理', '测量', '土壤', '地质', '遥感', '土地'], Icons.terrain_rounded),
  (['机械', '工程', '制图', '材料', '建筑'], Icons.engineering_rounded),
  (['经济', '金融', '会计', '财务', '管理', '营销', '贸易', '投资'], Icons.trending_up_rounded),
  (['法学', '法律', '民法', '刑法', '经济法'], Icons.gavel_rounded),
  (['心理'], Icons.psychology_rounded),
  (['音乐', '声乐', '合唱', '舞蹈'], Icons.music_note_rounded),
  (['美术', '艺术', '设计', '绘画', '摄影', '书法', '影视'], Icons.palette_rounded),
  (['历史', '文学', '写作', '语文', '哲学', '文化', '社会'], Icons.history_edu_rounded),
  (['医学', '健康', '卫生', '急救'], Icons.health_and_safety_rounded),
  (['创业', '就业', '职业', '生涯', '劳动'], Icons.work_rounded),
];

/// 按课程名关键词选图标；没有匹配返回 null。
IconData? courseIcon(String name) {
  final lower = name.toLowerCase();
  for (final (keywords, icon) in _rules) {
    for (final keyword in keywords) {
      if (lower.contains(keyword.toLowerCase())) return icon;
    }
  }
  return null;
}

final _letterOrCjk = RegExp(r'[A-Za-z㐀-鿿]');

/// 课程名的首个汉字或字母（跳过标点、数字），没有时返回 null。
String? courseInitial(String name) =>
    _letterOrCjk.firstMatch(name)?.group(0)?.toUpperCase();

/// 课程色块：能识别学科就显示学科图标，否则显示课程名首字。底色按课程名取色。
class CourseGlyph extends StatelessWidget {
  final String name;
  final double size;

  /// 指定后覆盖按课程名匹配的图标（如课程清单里的「未排课」）。
  final IconData? icon;

  const CourseGlyph(this.name, {super.key, this.size = 44, this.icon});

  @override
  Widget build(BuildContext context) {
    final tone = getCourseTone(name);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? tone.dark : tone.light;
    final fg = dark ? tone.onDark : tone.onLight;
    final glyph = icon ?? courseIcon(name);
    final initial = glyph == null ? courseInitial(name) : null;

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: initial != null
          ? Text(
              initial,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: size * 0.44,
                height: 1,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            )
          : Icon(glyph ?? Icons.menu_book_rounded, size: size * 0.5, color: fg),
    );
  }
}
