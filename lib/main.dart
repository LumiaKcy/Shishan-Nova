import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'controllers/campus_controller.dart';
import 'controllers/guide_controller.dart';
import 'services/schedule_widget.dart';
import 'services/reminders.dart';
import 'theme/theme.dart';
import 'views/main_scaffold.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ShishanApp());
}

class ShishanApp extends StatefulWidget {
  const ShishanApp({super.key});

  @override
  State<ShishanApp> createState() => _ShishanAppState();
}

class _ShishanAppState extends State<ShishanApp> {
  late final CampusController _campusController;
  late final GuideController _guideController;
  void _syncAlerts() => syncAlerts(_campusController);
  late final ScheduleWidgetSync _widgetSync;

  @override
  void initState() {
    super.initState();
    _campusController = CampusController();
    _guideController = GuideController();
    _widgetSync = ScheduleWidgetSync(_campusController);
    _campusController.addListener(_syncAlerts);
  }

  @override
  void dispose() {
    _campusController.removeListener(_syncAlerts);
    _widgetSync.dispose();
    _campusController.dispose();
    _guideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _campusController,
      builder: (context, _) {
        return DynamicColorBuilder(
          builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
            final useDynamic = _campusController.dynamicColorEnabled;

            return MaterialApp(
              title: '狮山日日新',
              debugShowCheckedModeBanner: false,
              // 界面只有中文，系统语言是其他语言时日期选择器等控件也保持中文。
              locale: const Locale('zh', 'CN'),
              supportedLocales: const [Locale('zh', 'CN')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: AppTheme.light(useDynamic ? lightDynamic : null),
              darkTheme: AppTheme.dark(useDynamic ? darkDynamic : null),
              themeMode: ThemeMode.system,
              home: MainScaffold(
                controller: _campusController,
                guideController: _guideController,
              ),
            );
          },
        );
      },
    );
  }
}
