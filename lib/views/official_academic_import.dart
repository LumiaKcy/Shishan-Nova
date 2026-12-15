import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../services/official_academic_reader.dart';
import 'official_timetable_screen.dart';

Future<void> openOfficialAcademicImport(
  BuildContext context,
  CampusController controller,
  OfficialAcademicPage page,
  Term term,
) async {
  if (controller.state.busy || controller.state.restoring) return;
  if (controller.state.demo) {
    if (page == OfficialAcademicPage.exams) {
      await controller.queryExams();
    } else {
      controller.query(term, false);
    }
    return;
  }
  final account = controller.accountUsername;
  Future<void> save(Map<String, dynamic> data) async {
    if (controller.accountUsername != account) {
      throw ApiException('本机账号已变化，请重新查询');
    }
    await controller.saveOfficialAcademic(page, data, term);
  }

  final scores = page == OfficialAcademicPage.scores;
  final raw = await Navigator.of(context).push<Map<String, dynamic>>(
    MaterialPageRoute(
      builder: (_) => OfficialTimetableScreen(
        term: term,
        account: account,
        academic: page,
        saveScores: scores ? save : null,
      ),
    ),
  );
  if (!context.mounted || raw == null) return;
  if (scores) {
    HapticFeedback.successNotification();
    final count = controller.state.snapshot?.scores.length ?? 0;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${term.label} · 已同步 $count 门成绩')));
    return;
  }
  try {
    await save(raw);
    HapticFeedback.successNotification();
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error is ApiException ? error.message : '保存未完成，请重试'),
        ),
      );
    }
  }
}
