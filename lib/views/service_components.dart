import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../controllers/service_request.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import 'loading_views.dart';

String serviceValue(String value) => value.isEmpty ? '暂未提供' : value;

class ServiceFrame extends StatelessWidget {
  final String title;
  final Widget child;
  final bool demo;
  final Widget? leading;
  final List<Widget>? actions;
  const ServiceFrame({
    super.key,
    required this.title,
    required this.child,
    this.demo = false,
    this.leading,
    this.actions,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), leading: leading, actions: actions),
    body: SafeArea(
      top: false,
      child: ContentWidth(
        maxWidth: 1200,
        child: Column(
          children: [
            if (demo)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: StatusPill('演示数据 · 不查询真实校园记录', tone: Tone.tertiary),
              ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

class ServiceFeedback<T> extends StatelessWidget {
  final ServiceRequest<T> request;
  final VoidCallback retry;
  const ServiceFeedback({
    super.key,
    required this.request,
    required this.retry,
    this.skeletonRows = 4,
    this.loadingLabel = '正在从学校官网加载…',
  });
  final int skeletonRows;
  final String loadingLabel;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // First load: placeholder rows keep the page's shape. Refresh with
      // results already on screen: a thin bar, the old results stay readable.
      if (request.busy && request.value == null)
        SkeletonList(rows: skeletonRows, label: loadingLabel)
      else if (request.busy)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: LinearProgressIndicator(),
        ),
      if (request.error != null)
        Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  request.value == null
                      ? Icons.cloud_off_rounded
                      : Icons.history_rounded,
                  size: 20,
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                    if (request.value != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '下方保留上次查询结果，本次尚未更新。',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onErrorContainer,
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: request.busy ? null : retry,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('重试'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      if (request.updatedAt != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '上次查询 ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(request.updatedAt!))}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ],
  );
}

class ServiceField extends StatelessWidget {
  final String label, value;
  const ServiceField(this.label, this.value, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: Theme.of(context).colorScheme.primary),
        ),
        const SizedBox(height: 6),
        SelectableText(serviceValue(value)),
      ],
    ),
  );
}

class ServiceChoice extends StatelessWidget {
  final String label;
  final String? value;
  final Map<String, String>? labels;
  final List<String> options;
  final ValueChanged<String>? onChanged;
  const ServiceChoice({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.labels,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 280,
    child: DropdownButtonFormField<String>(
      key: ValueKey('$label:$value:${options.join(',')}'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      hint: const Text('请选择'),
      items: options
          .map(
            (v) => DropdownMenuItem(
              value: v,
              child: Text(
                labels?[v] ?? v,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: onChanged == null
          ? null
          : (v) {
              if (v != null) onChanged!(v);
            },
    ),
  );
}
