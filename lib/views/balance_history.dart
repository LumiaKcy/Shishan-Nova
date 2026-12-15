import 'package:flutter/material.dart';

import '../services/secure_storage.dart';
import '../services/reminders.dart';

double? readBalance(String text) {
  final match = RegExp(r'截止今日0点余额[：:\s￥¥]*(-?\d+(?:\.\d+)?)').firstMatch(text);
  return match == null ? null : double.tryParse(match[1]!);
}

class BalanceHistory extends StatefulWidget {
  final String? owner;
  final String room, balance;
  const BalanceHistory(this.owner, this.room, this.balance, {super.key});
  @override
  State<BalanceHistory> createState() => _History();
}

class _History extends State<BalanceHistory> {
  final today = DateTime.now().toString().substring(0, 10);
  Map<String, double> days = {};
  int limit = 0;
  String? alerted;
  bool ready = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final user = widget.owner;
    final amount = readBalance(widget.balance);
    if (user == null || amount == null) return;
    final old = (await StorageService.loadServiceData('power', user))?['data'];
    if (!mounted) return;
    if (old is Map && old['room'] == widget.room && old['days'] is Map) {
      days = Map<String, double>.from(old['days']);
      limit = old['limit'] ?? 0;
      alerted = old['alerted'];
    }
    days[today] = amount;
    while (days.length > 30) {
      days.remove(days.keys.first);
    }
    await save();
    if (mounted) setState(() => ready = true);
  }

  Future<void> save() async {
    if (limit > 0 && days[today]! <= limit && alerted != today) {
      await alerts.invokeMethod('low', '今日零点余额 ${days[today]}，请及时充值');
      alerted = today;
    }
    await StorageService.saveServiceData('power', widget.owner!, {
      'room': widget.room,
      'days': days,
      'limit': limit,
      'alerted': alerted,
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.owner == null) return const Text('导入课表确认账号后可记录余额趋势。');
    if (readBalance(widget.balance) == null) {
      return const Text('暂时无法识别余额，未记录趋势。');
    }
    if (!ready) return const SizedBox.shrink();
    final peak = days.values.fold<double>(1, (n, v) => n > v ? n : v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Text('低余额提醒 · 查询时检查，每天最多一次'),
        Wrap(
          spacing: 6,
          children: [
            for (final n in [0, 5, 10, 20, 30])
              ChoiceChip(
                label: Text(n == 0 ? '关闭' : '≤ $n'),
                selected: limit == n,
                onSelected: (_) async {
                  if (n != 0 &&
                      await alerts.invokeMethod<bool>('enable') != true) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text('请允许系统通知')));
                    }
                    return;
                  }
                  if (!mounted) return;
                  setState(() => limit = n);
                  await save();
                },
              ),
          ],
        ),
        if (limit > 0 && days[today]! <= limit)
          Text(
            '余额不足，请及时充值',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 16),
        Text(
          '余额趋势 · 最近 ${days.length} 个查询日',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (days.length == 1) const Text('下次跨日查询后可比较变化。'),
        for (final e in days.entries.toList().reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Text(e.key.substring(5)),
                const SizedBox(width: 12),
                Expanded(
                  child: LinearProgressIndicator(
                    value: (e.value / peak).clamp(0, 1),
                    minHeight: 8,
                  ),
                ),
                SizedBox(
                  width: 80,
                  child: Text(
                    e.value.toStringAsFixed(2),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
