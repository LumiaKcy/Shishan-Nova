import 'package:flutter/material.dart';

import '../models/guide_catalog.dart';
import '../models/service_catalog.dart';
import '../models/official_services.dart';
import 'campus_card_screen.dart';
import 'campus_bus_screen.dart';

import 'official_service_screen.dart';
import 'official_feed_screen.dart';
import 'official_links.dart';

void openGuideTopic(BuildContext context, GuideTopic topic) {
  if (topic.url != null) {
    openOfficialLink(context, topic.url!);
    return;
  }
  final page = switch (topic.service) {
    ServiceEntry.bus => const CampusBusScreen(),
    ServiceEntry.card => const CampusCardScreen(),

    ServiceEntry.borrowing => const OfficialServiceScreen(
      kind: OfficialServiceKind.borrowing,
    ),
    ServiceEntry.repair => const OfficialServiceScreen(
      kind: OfficialServiceKind.repair,
    ),
    ServiceEntry.contacts => const OfficialServiceScreen(
      kind: OfficialServiceKind.contacts,
    ),
    ServiceEntry.guides => const OfficialFeedScreen(
      initialFeed: OfficialFeed.guides,
    ),
    _ => null,
  };
  if (page != null) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}
