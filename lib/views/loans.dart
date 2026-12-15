import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import 'school_account_screen.dart';

class Loans {
  final int count;
  final int? overdue;
  final String? fee;
  final List<({String title, String date})> items;
  Loans(this.count, this.overdue, this.fee, this.items);
  factory Loans.parse(String raw) {
    final body = jsonDecode(raw);
    if (body is! Map || '${body['code']}' != '0' || body['data'] is! Map) {
      throw const FormatException();
    }
    final data = body['data'] as Map;
    final count = int.tryParse('${data['borrowCount']}');
    if (count == null || count < 0) throw const FormatException();
    final rows = data['shouldRepayList'];
    final items = <({String title, String date})>[];
    for (final row in rows is List ? rows : [data]) {
      if (row is! Map) continue;
      final title = row['shouldRepayBookName']?.toString().trim() ?? '';
      final date = row['shouldRepayBookDate']?.toString().trim() ?? '';
      if (title.isNotEmpty || date.isNotEmpty) {
        items.add((title: title.isEmpty ? '未提供书名' : title, date: date));
      }
    }
    if (count < items.length) throw const FormatException();
    final overdue = int.tryParse(
      '${data['bookPastDue'] ?? data['pastDueBookCount']}',
    );
    final fee = num.tryParse('${data['bookArrearage']}')?.toStringAsFixed(2);
    return Loans(count, overdue, fee, items);
  }
}

class LoanScreen extends StatefulWidget {
  final CampusController controller;
  const LoanScreen({super.key, required this.controller});
  @override
  State<LoanScreen> createState() => _LoanState();
}

class _LoanState extends State<LoanScreen> {
  Loans? loans;
  bool busy = false, login = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      login = false;
      loans = null;
    });
    try {
      if (widget.controller.state.demo) {
        loans = Loans(1, 0, '0.00', [(title: '植物学（示例）', date: '示例日期')]);
        return;
      }
      final raw = await const MethodChannel('dev.shishan.campus/library_seats')
          .invokeMethod<String>('loans')
          .timeout(const Duration(seconds: 24));
      if (raw == null) {
        login = true;
        return;
      }
      loans = Loans.parse(raw);
    } catch (_) {
      loans = null;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = loans;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的借阅'),
        actions: [
          IconButton(
            tooltip: '刷新借阅',
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              if (busy)
                const LinearProgressIndicator()
              else if (data == null) ...[
                Text(login ? '请先连接学校账号，再查询借阅记录。' : '暂时无法读取借阅信息，请稍后重试。'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (login) {
                      await openSchoolAccount(context, widget.controller);
                    }
                    if (mounted) await load();
                  },
                  child: Text(login ? '连接学校账号' : '重新查询'),
                ),
              ] else ...[
                if (widget.controller.state.demo) const Text('演示数据'),
                Card.filled(
                  color: theme.colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '在借 ${data.count} 册',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '逾期 ${data.overdue == null ? "—" : "${data.overdue} 册"}    ·    欠费 ${data.fee == null ? "—" : "¥${data.fee}"}',
                          style: TextStyle(
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  data.count == 0 ? '当前没有在借图书' : '应还清单',
                  style: theme.textTheme.titleMedium,
                ),
                for (final item in data.items)
                  Card.filled(
                    child: ListTile(
                      leading: const Icon(Icons.menu_book_rounded),
                      title: Text(item.title),
                      subtitle: Text(
                        item.date.isEmpty ? '暂未提供应还日期' : '应还日期  ${item.date}',
                      ),
                    ),
                  ),
                if (data.count > data.items.length)
                  Text('学校仅返回 ${data.items.length} 册明细，共在借 ${data.count} 册。'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
