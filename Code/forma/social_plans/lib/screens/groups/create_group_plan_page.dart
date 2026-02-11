import 'package:flutter/material.dart';

import '../plans/create_plan_page.dart';

class CreateGroupPlanPage extends StatelessWidget {
  final String groupId;
  const CreateGroupPlanPage({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    return CreatePlanPage(groupId: groupId);
  }
}
