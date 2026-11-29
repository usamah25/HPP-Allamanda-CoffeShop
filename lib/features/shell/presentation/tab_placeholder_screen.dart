import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:flutter/material.dart';

/// Informative placeholder for tabs whose feature sprint is scheduled in later phases.
class TabPlaceholderScreen extends StatelessWidget {
  const TabPlaceholderScreen({
    super.key,
    required this.titlePrefix,
    required this.titleAccent,
    required this.icon,
    required this.emptyTitle,
    required this.description,
  });

  final String titlePrefix;
  final String titleAccent;
  final IconData icon;
  final String emptyTitle;
  final String description;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        AccentTitle(prefix: titlePrefix, accentWord: titleAccent),
        const SizedBox(height: AppSpacing.md),
        AppEmptyView(
          icon: icon,
          title: emptyTitle,
          description: description,
        ),
      ],
    );
  }
}
