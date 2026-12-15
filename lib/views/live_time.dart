import 'dart:async';

import 'package:flutter/material.dart';

class LiveTimeBuilder extends StatefulWidget {
  final Widget Function(BuildContext, DateTime) builder;
  const LiveTimeBuilder({super.key, required this.builder});
  @override
  State<LiveTimeBuilder> createState() => _LiveTimeBuilderState();
}

class _LiveTimeBuilderState extends State<LiveTimeBuilder>
    with WidgetsBindingObserver {
  Timer? _timer;
  DateTime _now = DateTime.now();
  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _now = DateTime.now());
      _start();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}
