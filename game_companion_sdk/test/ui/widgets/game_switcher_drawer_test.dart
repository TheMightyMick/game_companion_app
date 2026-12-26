import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/ui/widgets/game_switcher_drawer.dart';

void main() {
  testWidgets(
    'GameSwitcherDrawer displays CC BY 4.0 map tile attribution in drawer footer',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: GameSwitcherDrawer(),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.scrollUntilVisible(
        find.byKey(const Key('drawer_attribution_footer')),
        100,
        scrollable: find.byType(Scrollable),
      );
      await tester.pump();

      expect(find.byKey(const Key('drawer_attribution_footer')), findsOneWidget);
      expect(find.text('Credits & Attribution'), findsOneWidget);
      expect(
        find.text('Map tiles © GTA VI Landmarks (map.gtadb.org), CC BY 4.0'),
        findsOneWidget,
      );
    },
  );
}
