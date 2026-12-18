import 'dart:math' as math;

import 'school_calendar_screen.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../services/school_calendar.dart';
import '../theme/motion.dart';

enum Tone { primary, secondary, tertiary, error, surface }

class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 36});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.35),
      ),
      child: Center(
        child: Text(
          '山',
          style: TextStyle(
            color: theme.colorScheme.onPrimaryContainer,
            fontSize: size * 0.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  final String text;
  final Tone tone;

  const StatusPill(this.text, {super.key, this.tone = Tone.secondary});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Color bg;
    Color fg;

    switch (tone) {
      case Tone.primary:
        bg = cs.primaryContainer;
        fg = cs.onPrimaryContainer;
        break;
      case Tone.secondary:
        bg = cs.secondaryContainer;
        fg = cs.onSecondaryContainer;
        break;
      case Tone.tertiary:
        bg = cs.tertiaryContainer;
        fg = cs.onTertiaryContainer;
        break;
      case Tone.error:
        bg = cs.errorContainer;
        fg = cs.onErrorContainer;
        break;
      case Tone.surface:
        bg = cs.surfaceContainerHighest;
        fg = cs.onSurfaceVariant;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: fg, fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// 在大色块右下角衬一个淡色大图标，略微出界；外层负责按圆角裁切。
class CardGlyph extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Widget child;

  const CardGlyph({
    super.key,
    required this.icon,
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 矮卡片里图标跟着缩小，避免只剩半截看不出是什么。
            final size = math.min(158.0, constraints.maxHeight * 1.06);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  right: -size * .13,
                  bottom: -size * .19,
                  child: Icon(
                    icon,
                    size: size,
                    color: color.withValues(alpha: .11),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      child,
    ],
  );
}

class HeroCard extends StatelessWidget {
  final Widget child;

  /// 右下角的淡色大图标，不传则不显示。
  final IconData? glyph;
  final Tone tone;
  final VoidCallback? onClick;

  const HeroCard({
    super.key,
    required this.child,
    this.glyph,
    this.tone = Tone.primary,
    this.onClick,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Color bg;
    Color fg;

    switch (tone) {
      case Tone.primary:
        bg = cs.primaryContainer;
        fg = cs.onPrimaryContainer;
        break;
      case Tone.secondary:
        bg = cs.secondaryContainer;
        fg = cs.onSecondaryContainer;
        break;
      case Tone.tertiary:
        bg = cs.tertiaryContainer;
        fg = cs.onTertiaryContainer;
        break;
      case Tone.error:
        bg = cs.errorContainer;
        fg = cs.onErrorContainer;
        break;
      case Tone.surface:
        bg = cs.surfaceContainerHigh;
        fg = cs.onSurface;
        break;
    }

    Widget body = Padding(padding: const EdgeInsets.all(20), child: child);
    if (glyph != null) body = CardGlyph(icon: glyph!, color: fg, child: body);
    final card = Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(24),
      ),
      child: DefaultTextStyle(
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: fg),
        child: IconTheme(
          data: IconThemeData(color: fg),
          child: body,
        ),
      ),
    );

    if (onClick != null) {
      return InkWell(
        onTap: onClick,
        borderRadius: BorderRadius.circular(24),
        child: card,
      );
    }
    return card;
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const SectionHeader(this.title, [this.subtitle, Key? key]) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold, color: cs.onSurface),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(width: 8),
            Text(
              subtitle!,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class SegmentItem extends StatelessWidget {
  final Widget child;
  final int index;
  final int count;
  final VoidCallback? onClick;
  final Color? color;

  const SegmentItem({
    super.key,
    required this.child,
    required this.index,
    required this.count,
    this.onClick,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = color ?? cs.surfaceContainerLow;

    BorderRadius radius;
    if (count == 1) {
      radius = BorderRadius.circular(20);
    } else if (index == 0) {
      radius = const BorderRadius.vertical(
        top: Radius.circular(20),
        bottom: Radius.circular(6),
      );
    } else if (index == count - 1) {
      radius = const BorderRadius.vertical(
        top: Radius.circular(6),
        bottom: Radius.circular(20),
      );
    } else {
      radius = BorderRadius.circular(6);
    }

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: SizedBox(
        width: double.infinity,
        child: onClick == null
            ? Material(
                color: bg,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: content,
              )
            : MorphInk(
                color: bg,
                radius: radius,
                // 按住时四角收成同样大小，从相邻的行里「脱开」。
                pressed: BorderRadius.circular(16),
                onTap: onClick,
                child: content,
              ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 36, color: cs.onPrimaryContainer),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          if (subtitle.isNotEmpty) const SizedBox(height: 8),
          if (subtitle.isNotEmpty)
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

/// 圆角搜索框。关键词由外部保存，清空、重置筛选或切换账号时输入框随之更新。
class KeywordField extends StatefulWidget {
  final String query;
  final String hintText;
  final Color fillColor;
  final ValueChanged<String> onChanged;

  const KeywordField({
    super.key,
    required this.query,
    required this.hintText,
    required this.fillColor,
    required this.onChanged,
  });

  @override
  State<KeywordField> createState() => _KeywordFieldState();
}

class _KeywordFieldState extends State<KeywordField> {
  late final _text = TextEditingController(text: widget.query);

  @override
  void didUpdateWidget(KeywordField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 相同时不写回，避免打断输入法正在组词的内容。
    if (widget.query != _text.text) _text.text = widget.query;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    decoration: InputDecoration(
      hintText: widget.hintText,
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: widget.query.isNotEmpty
          ? IconButton(
              tooltip: '清空搜索',
              icon: const Icon(Icons.clear_rounded),
              onPressed: () => widget.onChanged(''),
            )
          : null,
      filled: true,
      fillColor: widget.fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(50),
        borderSide: BorderSide.none,
      ),
    ),
    onChanged: widget.onChanged,
  );
}

class TermPickerDialog extends StatelessWidget {
  final Term currentTerm;
  final ValueChanged<Term> onSelect;

  const TermPickerDialog({
    super.key,
    required this.currentTerm,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final nowYear = DateTime.now().year;
    final terms = <Term>[];
    for (var y = nowYear; y >= nowYear - 5; y--) {
      // 与学年倒序一致：同学年较晚的第二学期在前。
      terms.add(Term(y, 2));
      terms.add(Term(y, 1));
    }

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.event_note_rounded),
          SizedBox(width: 8),
          Text('选择学期'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 360,
        child: ListView.builder(
          itemCount: terms.length,
          itemBuilder: (context, index) {
            final t = terms[index];
            final selected = t == currentTerm;
            return ListTile(
              title: Text(t.label),
              leading: Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? Theme.of(context).colorScheme.primary : null,
              ),
              onTap: () {
                Navigator.of(context).pop();
                onSelect(t);
              },
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: selected,
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

class TeachingStartDialog extends StatefulWidget {
  final Term term;
  final DateTime? currentDate;
  final ValueChanged<DateTime?> onSave;

  const TeachingStartDialog({
    super.key,
    required this.term,
    this.currentDate,
    required this.onSave,
  });

  @override
  State<TeachingStartDialog> createState() => _TeachingStartDialogState();
}

class _TeachingStartDialogState extends State<TeachingStartDialog> {
  DateTime? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.currentDate;
  }

  @override
  Widget build(BuildContext context) {
    final recommended = recommendedTeachingStart(widget.term);
    return AlertDialog(
      scrollable: true,
      title: const Row(
        children: [
          Icon(Icons.edit_calendar_rounded),
          SizedBox(width: 8),
          Text('设置开学日期'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '请选择校历第 1 周的周一，用于计算课表周次和日期。部分年级的第一天上课可能在之后。',
            style: TextStyle(fontSize: 14),
          ),
          TextButton.icon(
            onPressed: () => openSchoolCalendar(context),
            icon: const Icon(Icons.date_range_rounded),
            label: const Text('参考官方校历'),
          ),
          if (recommended != null)
            FilledButton.tonalIcon(
              onPressed: _selected == recommended
                  ? null
                  : () => setState(() => _selected = recommended),
              icon: const Icon(Icons.event_available_rounded),
              label: Text(
                '使用校历推荐 · ${DateFormat('yyyy-MM-dd').format(recommended)}',
              ),
            )
          else
            const Text('此学期暂无校历推荐，请手动选择。'),
          const SizedBox(height: 16),
          ListTile(
            title: Text(
              _selected != null
                  ? '${DateFormat('yyyy 年 M 月 d 日').format(_selected!)} 星期${'一二三四五六日'[_selected!.weekday - 1]}'
                  : '尚未设置',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text('点击更改日期'),
            trailing: const Icon(Icons.calendar_today_rounded),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            onTap: () async {
              final now = DateTime.now();
              final initial =
                  _selected ??
                  recommended ??
                  now.subtract(Duration(days: now.weekday - 1));
              final picked = await showDatePicker(
                context: context,
                initialDate: initial,
                firstDate: DateTime(
                  initial.year < now.year - 2 ? initial.year : now.year - 2,
                ),
                lastDate: DateTime(
                  initial.year >= now.year + 2
                      ? initial.year + 1
                      : now.year + 2,
                ),
                selectableDayPredicate: (date) =>
                    date.weekday == DateTime.monday,
              );
              if (mounted && picked != null) {
                setState(() => _selected = picked);
              }
            },
          ),
        ],
      ),
      actions: [
        if (widget.currentDate != null)
          TextButton(
            onPressed: () {
              widget.onSave(null);
              Navigator.of(context).pop();
            },
            child: const Text('清除日期', style: TextStyle(color: Colors.red)),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            widget.onSave(_selected);
            Navigator.of(context).pop();
          },
          child: const Text('确定'),
        ),
      ],
    );
  }
}
