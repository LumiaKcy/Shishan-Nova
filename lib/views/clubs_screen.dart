import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import '../controllers/library_clubs_controller.dart';
import '../models/library_clubs.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import '../services/public_content.dart';
import '../services/official_clubs.dart';
import 'official_links.dart';
import 'service_components.dart';

class ClubsScreen extends StatefulWidget {
  final CampusController controller;
  final OfficialClubs directory;
  const ClubsScreen({
    super.key,
    required this.controller,
    this.directory = const OfficialClubs(),
  });
  @override
  State<ClubsScreen> createState() => _ClubsScreenState();
}

class _ClubsScreenState extends State<ClubsScreen> {
  late final _data = ClubsController(
    directory: widget.directory,
    demo: widget.controller.state.demo,
  );
  final _keyword = TextEditingController();
  @override
  void initState() {
    super.initState();
    _data.load();
  }

  @override
  void dispose() {
    _keyword.dispose();
    _data.dispose();
    super.dispose();
  }

  Widget _list() {
    final clubs = _data.filtered;
    return ListView.builder(
      key: const PageStorageKey('clubs-list'),
      padding: const EdgeInsets.all(20),
      itemCount: clubs.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _keyword,
                decoration: InputDecoration(
                  labelText: '查找社团',
                  hintText: '社团名称',
                  prefixIcon: const Icon(Icons.search_rounded),
                  border: const OutlineInputBorder(),
                  suffixIcon: _keyword.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清除搜索',
                          onPressed: () {
                            _keyword.clear();
                            _data.filter('');
                          },
                          icon: const Icon(Icons.clear_rounded),
                        ),
                ),
                onChanged: _data.filter,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _data.list.busy ? null : _data.load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('刷新社团列表'),
              ),
              ServiceFeedback(
                request: _data.list,
                retry: _data.load,
                loadingLabel: '正在加载社团名录…',
              ),
              if (_data.list.value != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '${widget.controller.state.demo ? '' : '校团委公示 · '}共 ${_data.list.value!.length} 个社团 · 当前 ${clubs.length} 个',
                  ),
                ),
              if (_data.list.value != null && clubs.isEmpty)
                EmptyState(
                  icon: Icons.groups_outlined,
                  title: _data.list.value!.isEmpty ? '暂无社团信息' : '没有找到社团',
                  subtitle: _data.list.value!.isEmpty
                      ? '可稍后刷新列表。'
                      : '试试社团名称中的其他关键词。',
                ),
            ],
          );
        }
        final club = clubs[index - 1];
        final showIndex =
            club.index.isNotEmpty &&
            (index == 1 || clubs[index - 2].index != club.index);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showIndex)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 0, 8),
                child: Text(
                  club.index,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.primary),
                ),
              ),
            Card.filled(
              color: _data.selected?.id == club.id
                  ? Theme.of(context).colorScheme.secondaryContainer
                  : null,
              child: ListTile(
                contentPadding: const EdgeInsets.all(12),
                leading: SizedBox(
                  width: 48,
                  height: 48,
                  child: ClubImage(url: club.avatar),
                ),
                title: Text(club.name),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _data.choose(club),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _details() {
    final club = _data.selected!;
    return ListView(
      key: ValueKey('club-detail-${club.id}'),
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: SizedBox(
            width: 168,
            height: 168,
            child: InkWell(
              onTap: clubImageUrl(club.avatar) == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => _ClubImageScreen(club: club),
                      ),
                    ),
              child: ClubImage(url: club.avatar, detailed: true),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(club.name, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        if (club.reviewYear.isNotEmpty)
          ServiceField(
            '校团委年度审查',
            '${club.reviewYear} 年度 · ${club.reviewGrade} 级',
          ),
        if (club.introduction.isNotEmpty)
          ServiceField('社团简介', libraryDescription(club.introduction)),
        const SectionHeader('联系信息'),
        if (club.contacts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('校团委公示未提供社团联系方式'),
          ),
        for (final raw in club.contacts) _contact(raw),
        if (club.reviewYear.isNotEmpty) ...[
          OutlinedButton(
            onPressed: () => openOfficialLink(context, OfficialClubs.reviewUrl),
            child: const Text('查看校团委公示'),
          ),
          TextButton(
            onPressed: () =>
                openOfficialLink(context, OfficialClubs.activitiesUrl),
            child: const Text('浏览校团委社团动态'),
          ),
        ],
      ],
    );
  }

  Widget _contact(String raw) {
    final (label, value) = clubContact(raw);
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceField(label, value),
            if (value.isNotEmpty)
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: value));
                  if (mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('联系信息已复制')));
                  }
                },
                icon: const Icon(Icons.copy_rounded),
                label: const Text('复制联系信息'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _data,
    builder: (context, _) => LayoutBuilder(
      builder: (context, available) {
        final wide = available.maxWidth >= expandedWindowWidth,
            compactDetail = !wide && _data.selected != null;
        return PopScope(
          canPop: !compactDetail,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && mounted) _data.closeDetail();
          },
          child: ServiceFrame(
            title: compactDetail ? '社团详情' : '社团',
            demo: widget.controller.state.demo,
            leading: compactDetail
                ? IconButton(
                    tooltip: '返回社团列表',
                    onPressed: _data.closeDetail,
                    icon: const Icon(Icons.arrow_back_rounded),
                  )
                : null,
            child: wide
                ? Row(
                    children: [
                      Expanded(flex: 5, child: _list()),
                      const VerticalDivider(width: 1),
                      Expanded(
                        flex: 6,
                        child: _data.selected == null
                            ? const Center(child: Text('选择社团查看介绍与联系信息'))
                            : _details(),
                      ),
                    ],
                  )
                : compactDetail
                ? _details()
                : _list(),
          ),
        );
      },
    ),
  );
}

class ClubImage extends StatelessWidget {
  final String url;
  final bool detailed;
  const ClubImage({super.key, required this.url, this.detailed = false});
  @override
  Widget build(BuildContext context) {
    final address = clubImageUrl(url);
    Widget fallback() => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Center(
        child: detailed
            ? const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.broken_image_outlined, size: 32),
                  SizedBox(height: 8),
                  Text('暂无可用图片'),
                ],
              )
            : const Icon(Icons.groups_rounded),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: address == null
          ? fallback()
          : Image.network(
              address,
              fit: BoxFit.contain,
              semanticLabel: '社团图片',
              errorBuilder: (_, _, _) => fallback(),
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const Center(child: Icon(Icons.image_outlined)),
            ),
    );
  }
}

class _ClubImageScreen extends StatelessWidget {
  final CampusClub club;
  const _ClubImageScreen({required this.club});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(club.name)),
    body: SafeArea(
      child: InteractiveViewer(
        minScale: 1,
        maxScale: 6,
        child: SizedBox.expand(
          child: ClubImage(url: club.avatar, detailed: true),
        ),
      ),
    ),
  );
}
