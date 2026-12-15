import 'package:flutter/material.dart';

import '../controllers/campus_controller.dart';
import 'official_power_screen.dart';

class PowerScreen extends StatelessWidget {
  final CampusController controller;
  const PowerScreen({super.key, required this.controller});
  @override
  Widget build(BuildContext context) => OfficialPowerScreen(
    controller: controller,
    key: ValueKey(controller.state.demo),
  );
}
