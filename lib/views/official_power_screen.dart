import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import 'adaptive_layout.dart';
import 'balance_history.dart';
import 'components.dart';
import 'school_account_screen.dart';

class CurrentPower {
  final String room;
  final double amount;
  const CurrentPower(this.room, this.amount);

  factory CurrentPower.parse(Map<String, String>? data, String? owner) {
    if (data?['status'] == 'login') {
      throw ApiException('请先连接学校账号，再查询宿舍余额。', expired: true);
    }
    if (data?['status'] == 'empty') {
      throw ApiException('水电系统尚未关联房间，请先在学校公寓服务中确认住宿信息。');
    }
    if (data == null || data['status'] != 'ok') {
      throw ApiException('暂时无法连接学校水电系统，请稍后重试。');
    }
    final username = data['username'] ?? '';
    if (owner != null &&
        RegExp(r'^\d{5,20}$').hasMatch(username) &&
        username != owner) {
      throw ApiException('学校账号与本机档案不一致，请切换回原账号。', expired: true);
    }
    final amount = double.tryParse(data['balance'] ?? '');
    if (amount == null ||
        !amount.isFinite ||
        [
          'buildingName',
          'floorNum',
          'roomNo',
        ].any((k) => data[k]?.trim().isEmpty ?? true)) {
      throw ApiException('学校返回的房间或余额不完整，请稍后重试。');
    }
    return CurrentPower(
      '${data['buildingName']}-${data['floorNum']}楼-${data['roomNo']}',
      amount,
    );
  }
}

class OfficialPowerScreen extends StatefulWidget {
  final CampusController controller;
  const OfficialPowerScreen({super.key, required this.controller});
  @override
  State<OfficialPowerScreen> createState() => _OfficialPowerScreenState();
}

class _OfficialPowerScreenState extends State<OfficialPowerScreen> {
  static const channel = MethodChannel('dev.shishan.campus/power');
  CurrentPower? reading;
  ApiException? error;
  bool loading = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (loading) return;
    if (widget.controller.state.demo) {
      setState(() => reading = const CurrentPower('博园 101（示例）', 23.45));
      return;
    }
    setState(() {
      loading = true;
      error = null;
      reading = null;
    });
    final owner = widget.controller.accountUsername;
    try {
      final data = await channel
          .invokeMapMethod<String, String>('current')
          .timeout(const Duration(seconds: 25));
      if (!mounted) return;
      if (widget.controller.accountUsername != owner) {
        throw ApiException('账号已变化，请重新查询。');
      }
      reading = CurrentPower.parse(data, owner);
    } catch (e) {
      error = e is ApiException ? e : ApiException('未能读取宿舍余额，请检查网络后重试。');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.controller.state.demo;
    final value = demo ? const CurrentPower('博园 101（示例）', 23.45) : reading;
    return Scaffold(
      appBar: AppBar(
        title: const Text('宿舍电量'),
        actions: [
          IconButton(
            tooltip: '刷新余额',
            onPressed: loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ContentWidth(
          maxWidth: 680,
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(18),
              children: [
                if (value != null) ...[
                  HeroCard(
                    glyph: Icons.bolt_rounded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value.room,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Text('今日零点余额（元）'),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '¥ ${value.amount.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 40,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(demo ? '演示数据，仅供预览。' : '不含今日用电，以学校结算为准'),
                  if (!demo)
                    BalanceHistory(
                      widget.controller.accountUsername,
                      value.room,
                      '截止今日0点余额：￥${value.amount.toStringAsFixed(2)}元',
                    ),
                ] else if (loading) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 22),
                  const Center(child: Text('正在查询宿舍余额…')),
                ] else if (error != null) ...[
                  const SizedBox(height: 36),
                  const Icon(Icons.bolt_outlined, size: 48),
                  const SizedBox(height: 16),
                  Text(error!.message, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  if (error!.expired)
                    FilledButton(
                      onPressed: () async {
                        await openSchoolAccount(context, widget.controller);
                        if (mounted &&
                            widget.controller.schoolPortalConnected) {
                          await _load();
                        }
                      },
                      child: const Text('连接学校账号'),
                    ),
                  TextButton(onPressed: _load, child: const Text('重新查询')),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
