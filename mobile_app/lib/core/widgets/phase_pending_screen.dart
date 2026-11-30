import 'package:flutter/material.dart';

/// An honest placeholder for a screen whose feature is built in a later
/// phase. It has no buttons that pretend to work.
class PhasePendingScreen extends StatelessWidget {
  const PhasePendingScreen({
    super.key,
    required this.title,
    required this.phase,
    required this.description,
    this.icon = Icons.construction_rounded,
    this.showAppBar = false,
  });

  final String title;
  final int phase;
  final String description;
  final IconData icon;
  final bool showAppBar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Icon(icon,
                    size: 44, color: theme.colorScheme.onPrimaryContainer),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Being built in Phase $phase',
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return showAppBar
        ? Scaffold(appBar: AppBar(title: Text(title)), body: content)
        : SafeArea(child: content);
  }
}
