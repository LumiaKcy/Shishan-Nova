import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/school_calendar.dart';
import 'adaptive_layout.dart';

Future<void> openSchoolCalendar(BuildContext context) => Navigator.of(
  context,
).push<void>(MaterialPageRoute(builder: (_) => const SchoolCalendarScreen()));

class SchoolCalendarScreen extends StatefulWidget {
  final SchoolCalendarStore? store;
  const SchoolCalendarScreen({super.key, this.store});
  @override
  State<SchoolCalendarScreen> createState() => _SchoolCalendarScreenState();
}

class _SchoolCalendarScreenState extends State<SchoolCalendarScreen> {
  late final SchoolCalendarStore _store = widget.store ?? SchoolCalendarStore();
  final _transform = TransformationController();
  Uint8List? _bytes;
  DateTime? _checked;
  int _index = 0, _generation = 0;
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = refresh
          ? await _store.refresh(schoolCalendarImages[_index])
          : await _store.load(schoolCalendarImages[_index]);
      if (!mounted || generation != _generation) return;
      setState(() {
        _bytes = result.$1;
        _checked = result.$2;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = _bytes == null
              ? '暂时无法获取校历图片，请联网后点右上角刷新，或打开原网页。'
              : '更新失败，仍可查看已保存的图片。请稍后重试。',
        );
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _generation++;
    _transform.dispose();
    if (widget.store == null) _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('校历'),
      actions: [
        IconButton(
          tooltip: '更新当前图片',
          onPressed: _busy ? null : () => _load(refresh: true),
          icon: const Icon(Icons.refresh_rounded),
        ),
        IconButton(
          tooltip: '还原缩放',
          onPressed: () => _transform.value = Matrix4.identity(),
          icon: const Icon(Icons.fit_screen_rounded),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: ContentWidth(
        maxWidth: 1400,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '2026—2027 学年',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    segments: [
                      for (var i = 0; i < schoolCalendarImages.length; i++)
                        ButtonSegment(
                          value: i,
                          label: Text(schoolCalendarImages[i].label),
                        ),
                    ],
                    selected: {_index},
                    onSelectionChanged: _busy
                        ? null
                        : (value) {
                            setState(() {
                              _index = value.single;
                              _bytes = null;
                              _checked = null;
                              _transform.value = Matrix4.identity();
                            });
                            _load();
                          },
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '第一、二学期同图 · 双指缩放，拖动查看。周次起点以校历第 1 周为准，报到或上课日期可能不同。',
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _checked == null
                        ? '首次查看需要联网，之后可离线查看'
                        : '图片缓存于 ${DateFormat('yyyy-MM-dd HH:mm').format(_checked!.toLocal())} · 可离线查看',
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('来源：华中农业大学本科生院'),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const _OfficialCalendarPage(),
                          ),
                        ),
                        child: const Text('打开原网页'),
                      ),
                    ],
                  ),
                  if (_error != null)
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            Expanded(
              child: ClipRect(
                child: ColoredBox(
                  color: Colors.white,
                  child: SizedBox.expand(
                    child: _bytes == null
                        ? Center(
                            child: _busy
                                ? const CircularProgressIndicator()
                                : const Icon(
                                    Icons.image_not_supported_outlined,
                                    size: 40,
                                    color: Colors.black45,
                                  ),
                          )
                        : InteractiveViewer(
                            transformationController: _transform,
                            minScale: 1,
                            maxScale: 8,
                            child: Center(
                              child: Image.memory(
                                _bytes!,
                                fit: BoxFit.contain,
                                semanticLabel:
                                    '官方${schoolCalendarImages[_index].label}，可放大查看',
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _OfficialCalendarPage extends StatefulWidget {
  const _OfficialCalendarPage();
  @override
  State<_OfficialCalendarPage> createState() => _OfficialCalendarPageState();
}

class _OfficialCalendarPageState extends State<_OfficialCalendarPage> {
  WebViewController? _controller;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    try {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.disabled)
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) {
              final uri = Uri.tryParse(request.url);
              return uri?.scheme == 'https' && uri?.host == 'bksy.hzau.edu.cn'
                  ? NavigationDecision.navigate
                  : NavigationDecision.prevent;
            },
            onWebResourceError: (error) {
              if (mounted && error.isForMainFrame == true) {
                setState(() => _failed = true);
              }
            },
          ),
        )
        ..loadRequest(Uri.parse(schoolCalendarSource));
    } catch (_) {
      _failed = true;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('本科生院 · 官方校历')),
    body: _failed || _controller == null
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: SelectableText(
                '网页暂时无法打开，请稍后重试。\n官方来源：$schoolCalendarSource',
              ),
            ),
          )
        : WebViewWidget(controller: _controller!),
  );
}
