import 'package:flutter/material.dart';

import '../controllers/campus_controller.dart';
import '../theme/motion.dart';
import 'adaptive_layout.dart';
import 'exam_screen.dart';
import 'score_screen.dart';
import 'sports_screen.dart';

enum AcademicSection { scores, exams, sports }

class AcademicScreen extends StatelessWidget {
  final CampusController controller;
  final AcademicSection section;
  final ValueChanged<AcademicSection> onSelect;
  final bool active;
  const AcademicScreen({
    super.key,
    required this.controller,
    required this.section,
    required this.onSelect,
    required this.active,
  });
  @override
  Widget build(BuildContext context) {
    final showIcons =
        MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(14) <= 18;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SegmentedButton<AcademicSection>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: AcademicSection.scores,
                icon: !showIcons ? null : const Icon(Icons.grade_rounded),
                label: const Text('成绩'),
              ),
              ButtonSegment(
                value: AcademicSection.exams,
                icon: !showIcons ? null : const Icon(Icons.assignment_rounded),
                label: const Text('考试'),
              ),
              ButtonSegment(
                value: AcademicSection.sports,
                icon: !showIcons ? null : const Icon(Icons.sports_rounded),
                label: const Text('体育'),
              ),
            ],
            selected: {section},
            onSelectionChanged: (selected) => onSelect(selected.single),
          ),
        ),
        Expanded(
          child: FadeIndexedStack(
            index: section.index,
            children: [
              ContentWidth(
                maxWidth: 960,
                child: ScoreScreen(controller: controller),
              ),
              ExamScreen(
                controller: controller,
                embedded: true,
                active: active && section == AcademicSection.exams,
              ),
              SportsScreen(
                controller: controller,
                onOpenAcademics: () => onSelect(AcademicSection.scores),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
