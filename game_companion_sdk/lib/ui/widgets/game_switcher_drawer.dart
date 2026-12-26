import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../sdk/registry/game_registry.dart';
import '../../sdk/models/game_manifest.dart';
import '../providers/onboarding_provider.dart';

class GameSwitcherDrawer extends ConsumerWidget {
  const GameSwitcherDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(gameRegistryProvider);
    final currentGameId = ref.watch(currentGameIdProvider);
    final games = registry.allGames;
    final attributions = games
        .expand((g) => <String?>[
              g.mapConfig?.attribution,
              g.mapConfig?.vectorAttribution,
              ...?g.mapConfig?.additionalAttributions,
            ])
        .whereType<String>()
        .where((text) => text.isNotEmpty)
        .toSet()
        .toList(growable: false);

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/icons/app_icon.png',
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Games Companion',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onPrimaryContainer,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Select Game',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer
                                  .withValues(alpha: 0.8),
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ...games.map((game) {
            final isSelected = game.id == currentGameId;
            return ListTile(
              title: Text(game.title),
              subtitle: game.status == GameStatus.comingSoon
                  ? const Text('Coming Soon')
                  : null,
              selected: isSelected,
              onTap: () {
                ref.read(currentGameIdProvider.notifier).state = game.id;
                Navigator.of(context).pop();
              },
            );
          }),
          const Divider(),
          ListTile(
            key: const Key('drawer_replay_tutorial_tile'),
            leading: const Icon(Icons.school_outlined),
            title: const Text('Replay App Tutorial'),
            subtitle: const Text('Quick tour of Map, Wiki & Guides'),
            onTap: () {
              Navigator.of(context).pop();
              ref.read(onboardingStepProvider.notifier).state = 0;
              ref.read(onboardingCompletedProvider.notifier).resetOnboarding();
            },
          ),
          if (attributions.isNotEmpty) ...[
            const Divider(),
            SafeArea(
              top: false,
              child: Padding(
                key: const Key('drawer_attribution_footer'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Credits & Attribution',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 4),
                    for (final credit in attributions)
                      Text(
                        credit,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
