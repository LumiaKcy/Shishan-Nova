import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import '../models/home_layout.dart';
import 'adaptive_layout.dart';
import 'service_catalog_view.dart';

void openHomeLayout(BuildContext context, CampusController controller) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HomeLayoutScreen(controller: controller),
      ),
    );

class HomeLayoutScreen extends StatefulWidget {
  final CampusController controller;
  const HomeLayoutScreen({super.key, required this.controller});
  @override
  State<HomeLayoutScreen> createState() => _HomeLayoutScreenState();
}

class _HomeLayoutScreenState extends State<HomeLayoutScreen> {
  late List<HomeModule> _order;
  late final _hidden = Set<HomeModule>.of(widget.controller.hiddenModules);
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _order = List.of(widget.controller.homeOrder);
  }

  void _move(int from, int to) => setState(() {
    _order.insert(to, _order.removeAt(from));
  });
  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.setHomeOrder(_order, hidden: _hidden);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '未能保存排序，请重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('首页管理'),
      actions: [
        TextButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: ContentWidth(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: const Text('首页常用入口'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openHomeServicesEditor(context, widget.controller),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Text('点击模块显示或隐藏，拖动手柄调整顺序，保存后生效。'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.all(16),
                buildDefaultDragHandles: false,
                onReorderStart: (_) => HapticFeedback.selectionClick(),
                onReorderEnd: (_) => HapticFeedback.lightImpact(),
                itemCount: _order.length,
                onReorderItem: _saving ? (_, _) {} : _move,
                itemBuilder: (context, i) => Card.filled(
                  key: ValueKey(_order[i]),
                  child: ListTile(
                    leading: Tooltip(
                      message: '拖动${_order[i].label}',
                      child: ReorderableDragStartListener(
                        index: i,
                        enabled: !_saving,
                        child: const SizedBox(
                          width: 32,
                          height: 48,
                          child: ColoredBox(
                            color: Colors.transparent,
                            child: Center(
                              child: Icon(Icons.drag_handle_rounded),
                            ),
                          ),
                        ),
                      ),
                    ),
                    title: Text(_order[i].label),
                    subtitle: Text(
                      _order[i] == HomeModule.shortcuts
                          ? '常驻 · 包含全部服务'
                          : _hidden.contains(_order[i])
                          ? '已隐藏，点击显示'
                          : _order[i].description,
                    ),
                    onTap: _saving || _order[i] == HomeModule.shortcuts
                        ? null
                        : () => setState(() {
                            if (!_hidden.remove(_order[i])) {
                              _hidden.add(_order[i]);
                            }
                          }),
                    textColor: _hidden.contains(_order[i])
                        ? Theme.of(context).colorScheme.outline
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '上移${_order[i].label}',
                          onPressed: _saving || i == 0
                              ? null
                              : () => _move(i, i - 1),
                          icon: const Icon(Icons.arrow_upward_rounded),
                        ),
                        IconButton(
                          tooltip: '下移${_order[i].label}',
                          onPressed: _saving || i == _order.length - 1
                              ? null
                              : () => _move(i, i + 1),
                          icon: const Icon(Icons.arrow_downward_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: OutlinedButton(
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        _hidden.clear();
                        _order = List.of(defaultHomeOrder);
                      }),
                child: const Text('恢复默认布局'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
