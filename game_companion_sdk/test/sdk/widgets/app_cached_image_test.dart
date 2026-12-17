import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/widgets/app_cached_image.dart';
import 'package:cached_network_image/cached_network_image.dart';

void main() {
  group('AppCachedImage Widget Tests', () {
    testWidgets('Renders placeholder and CircularProgressIndicator initially', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppCachedImage(
              imageUrl: 'https://example.com/loading.webp',
            ),
          ),
        ),
      );

      expect(find.byType(CachedNetworkImage), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('Applies ClipRRect when borderRadius is provided', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppCachedImage(
              imageUrl: 'https://example.com/image.webp',
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );

      final clipRRectFinder = find.byType(ClipRRect);
      expect(clipRRectFinder, findsOneWidget);

      final clipRRect = tester.widget<ClipRRect>(clipRRectFinder);
      expect(clipRRect.borderRadius, BorderRadius.circular(12));
    });

    testWidgets('Does not apply ClipRRect when borderRadius is null', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppCachedImage(
              imageUrl: 'https://example.com/image.webp',
              borderRadius: null,
            ),
          ),
        ),
      );

      expect(find.byType(ClipRRect), findsNothing);
    });

    testWidgets('Does not apply ClipRRect when borderRadius is BorderRadius.zero', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppCachedImage(
              imageUrl: 'https://example.com/image.webp',
              borderRadius: BorderRadius.zero,
            ),
          ),
        ),
      );

      expect(find.byType(ClipRRect), findsNothing);
    });

    testWidgets('Renders fallback cleanly when bundled asset is missing', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppCachedImage(
              imageUrl: 'assets/media/gta6/vehicles/does_not_exist.webp',
              width: 64,
              height: 64,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.image_not_supported), findsOneWidget);
    });

    testWidgets('Renders custom fallback widget when imageUrl is empty or asset fails', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AppCachedImage(
                  imageUrl: '',
                  fallback: Icon(Icons.broken_image, key: Key('empty_fallback')),
                ),
                AppCachedImage(
                  imageUrl: 'assets/media/gta6/weapons/missing_gun.webp',
                  fallbackIcon: Icons.warning_amber,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(const Key('empty_fallback')), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber), findsOneWidget);
    });
  });

  group('AppCachedImage.resolveOfflineAssetPath', () {
    test('maps GTAV vehicles and weapons URLs to bundled asset paths', () {
      expect(
        AppCachedImage.resolveOfflineAssetPath(
          'https://cdn.example.com/media/gtav/vehicles/adder.webp',
        ),
        'assets/media/gtav/vehicles/adder.webp',
      );
      expect(
        AppCachedImage.resolveOfflineAssetPath(
          'https://cdn.example.com/media/gtav/weapons/carbine_rifle.webp?v=2#thumb',
        ),
        'assets/media/gtav/weapons/carbine_rifle.webp',
      );
    });

    test('maps GTA VI media subfolders and strips query/fragment', () {
      for (final category in [
        'vehicles',
        'weapons',
        'clothing',
        'styles',
        'activities',
        'pois',
      ]) {
        expect(
          AppCachedImage.resolveOfflineAssetPath(
            'https://cdn.example.com/assets/media/gta6/$category/item_01.webp?t=123#img',
          ),
          'assets/media/gta6/$category/item_01.webp',
        );
      }
    });

    test('returns null for unsupported games or non-media URLs', () {
      expect(
        AppCachedImage.resolveOfflineAssetPath(
          'https://cdn.example.com/media/rdr2/vehicles/wagon.webp',
        ),
        isNull,
      );
      expect(
        AppCachedImage.resolveOfflineAssetPath('https://example.com/img.png'),
        isNull,
      );
      expect(AppCachedImage.resolveOfflineAssetPath(''), isNull);
    });
  });
}
