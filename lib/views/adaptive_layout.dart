import 'package:flutter/material.dart';

// Breakpoints follow Material / Flutter adaptive guidance and use available
// logical pixels, including split-screen windows, rather than device labels.
const mediumWindowWidth = 600.0;
const expandedWindowWidth = 840.0;

/// 给滚动内容的底部留出系统/底栏占位。液态玻璃底栏悬浮在内容之上（extendBody），
/// 此时 Scaffold 会把底栏高度放进 MediaQuery.padding.bottom；普通底栏下该值为 0。
EdgeInsets withBottomInset(BuildContext context, EdgeInsets padding) => padding
    .copyWith(bottom: padding.bottom + MediaQuery.paddingOf(context).bottom);

class ContentWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ContentWidth({super.key, required this.child, this.maxWidth = 840});
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SizedBox.expand(child: child),
    ),
  );
}
