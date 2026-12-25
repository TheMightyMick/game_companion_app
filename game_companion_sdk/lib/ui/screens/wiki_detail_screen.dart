import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../sdk/models/wiki_item.dart';
import '../../sdk/models/map_poi.dart';
import '../../sdk/registry/game_registry.dart';
import '../../sdk/widgets/app_cached_image.dart';
import '../providers/map_providers.dart';
import '../../sdk/map/coords_helper.dart';
import '../../sdk/map/target_map_position_provider.dart';
import '../utils/wiki_icon_helper.dart';

class WikiDetailScreen extends ConsumerWidget {
  final WikiItem item;
  const WikiDetailScreen({super.key, required this.item});

  String _formatPrice(int price, String? currency) {
    final negative = price < 0;
    final digits = price.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(digits[i]);
    }
    final formatted = '${negative ? '-' : ''}$buf';
    final normalizedCurrency = currency?.trim().toUpperCase();
    if (normalizedCurrency == null ||
        normalizedCurrency.isEmpty ||
        normalizedCurrency == 'USD' ||
        normalizedCurrency == r'$') {
      return '\$$formatted';
    }
    return '$formatted $normalizedCurrency';
  }

  Color _getStatColor(String statName, Color defaultColor) {
    final s = statName.toLowerCase();
    if (s.contains('speed') || s.contains('fire rate')) return const Color(0xFFFFB300);
    if (s.contains('damage') || s.contains('accel')) return const Color(0xFFFF3D00);
    if (s.contains('handling') || s.contains('accuracy')) return const Color(0xFF00E676);
    if (s.contains('braking') || s.contains('range')) return const Color(0xFF00B0FF);
    return defaultColor;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final manifest = ref.watch(activeGameManifestProvider);
    final calibration = manifest?.mapConfig?.calibration ?? kGtavMapCalibration;
    final meta = getWikiItemMetadata(item, manifest: manifest);
    // Attempt to find a matching POI
    final mapPoisAsync = ref.watch(mapPoiProvider);
    final allPois = mapPoisAsync.valueOrNull ?? [];
    final linkedPoiIds =
        item.effectivePoiIds.map((id) => id.toLowerCase()).toSet();

    final matchingPoi = allPois.cast<MapPointOfInterest?>().firstWhere(
      (poi) {
        if (poi == null) return false;
        final poiId = poi.id.trim().toLowerCase();
        final poiName = poi.name.trim().toLowerCase();
        final itemTitle = item.title.trim().toLowerCase();
        final itemId = item.id.trim().toLowerCase();

        if (linkedPoiIds.contains(poiId)) {
          return true;
        }
        if (poiName == itemTitle || poiId == itemId) {
          return true;
        }
        if (itemTitle.length >= 4 && poiName.contains(itemTitle)) {
          return true;
        }
        return false;
      },
      orElse: () => null,
    );

    final hasWhereToFind = item.spawnLocations.isNotEmpty ||
        item.acquisitionTips.isNotEmpty ||
        matchingPoi != null;

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              try {
                context.go('/wiki');
              } catch (_) {}
            }
          },
        ),
        title: Text(item.title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: Icon(meta.icon, color: meta.accentColor),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Hero Showcase Banner
          Stack(
            children: [
              Container(
                height: 230,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF1E2026),
                      Color(0xFF141519),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: meta.accentColor.withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: AppCachedImage(
                      imageUrl: item.thumbnailUrl,
                      height: 190,
                      fit: BoxFit.contain,
                      fallbackIcon: meta.icon,
                      fallbackColor: meta.accentColor,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: meta.accentColor.withValues(alpha: 0.6),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(meta.icon, size: 14, color: meta.accentColor),
                      const SizedBox(width: 6),
                      Text(
                        '${item.category} • ${meta.subType}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            elevation: 1.5,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(meta.icon, size: 16, color: meta.accentColor),
                      const SizedBox(width: 6),
                      Text(
                        item.category,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: meta.accentColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      if (item.price != null)
                        Container(
                          key: const Key('wiki_item_price_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E676).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFF00E676).withValues(alpha: 0.5),
                            ),
                          ),
                          child: Text(
                            _formatPrice(item.price!, item.currency),
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: const Color(0xFF00E676),
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ),
                    ],
                  ),
                  if (item.region != null && item.region!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.public,
                          size: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.region!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    item.description,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.4),
                  ),
                ],
              ),
            ),
          ),
          if (hasWhereToFind) ...[
            const SizedBox(height: 24),
            Row(
              key: const Key('wiki_where_to_find_section'),
              children: [
                Icon(Icons.explore, size: 22, color: meta.accentColor),
                const SizedBox(width: 8),
                Text(
                  'Where to Find & Tips',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              elevation: 1.5,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.spawnLocations.isNotEmpty) ...[
                      Text(
                        'Spawn & Purchase Locations',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: meta.accentColor,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: item.spawnLocations.map((loc) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: meta.accentColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: meta.accentColor.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.place_outlined,
                                  size: 15,
                                  color: meta.accentColor,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    loc,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    if (item.spawnLocations.isNotEmpty &&
                        item.acquisitionTips.isNotEmpty)
                      const Divider(height: 24),
                    if (item.acquisitionTips.isNotEmpty) ...[
                      Text(
                        'Acquisition & Upgrade Tips',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: meta.accentColor,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 10),
                      ...item.acquisitionTips.map((tip) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2.0),
                                child: Icon(
                                  Icons.lightbulb_outline,
                                  size: 17,
                                  color: meta.accentColor,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  tip,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    if (matchingPoi != null) ...[
                      if (item.spawnLocations.isNotEmpty ||
                          item.acquisitionTips.isNotEmpty)
                        const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const Key('wiki_view_on_map_button'),
                          icon: const Icon(Icons.map),
                          label: const Text('View Spawn on Map'),
                          onPressed: () {
                            final coords = inGameToMapCoordsForGame(
                              matchingPoi.gameX,
                              matchingPoi.gameY,
                              calibration,
                            );
                            final targetZoom = 4.5
                                .clamp(calibration.minZoom, calibration.maxZoom)
                                .toDouble();
                            ref.read(targetMapPositionProvider.notifier).state =
                                TargetMapPosition(
                              position: coords,
                              zoom: targetZoom,
                              poiId: matchingPoi.id,
                              shakeAndOpenCard: true,
                            );
                            context.go('/map');
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (item.stats.isNotEmpty) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                Icon(Icons.bar_chart, size: 22, color: meta.accentColor),
                const SizedBox(width: 8),
                Text('Statistics', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 1.5,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: item.stats.entries.map((e) {
                    final rawValue = e.value;
                    final bool isNormalizedRatio = rawValue is num &&
                        rawValue.toDouble() >= 0.0 &&
                        rawValue.toDouble() <= 1.0;
                    final double statValue =
                        isNormalizedRatio ? rawValue.toDouble() : 0.0;
                    final String formattedValue = isNormalizedRatio
                        ? '${(statValue * 100).toStringAsFixed(0)}%'
                        : '$rawValue';
                    final statColor = _getStatColor(e.key, meta.accentColor);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(e.key, style: Theme.of(context).textTheme.titleSmall),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  formattedValue,
                                  textAlign: TextAlign.end,
                                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: statColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (isNormalizedRatio) ...[
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: statValue,
                              minHeight: 10,
                              borderRadius: BorderRadius.circular(5),
                              color: statColor,
                              backgroundColor: statColor.withValues(alpha: 0.15),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
