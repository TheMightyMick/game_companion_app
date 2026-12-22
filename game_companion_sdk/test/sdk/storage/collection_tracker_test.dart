import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:game_companion_sdk/sdk/storage/collection_tracker.dart';

void main() {
  group('CollectionTrackerNotifier', () {
    late CollectionTrackerNotifier tracker;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tracker = CollectionTrackerNotifier(gameId: 'gta6');
    });

    test('Initial state is empty', () {
      expect(tracker.state, isEmpty);
      expect(tracker.isCollected('poi_1'), isFalse);
    });

    test('Toggle collection updates state', () {
      tracker.toggleCollection('poi_1');

      expect(tracker.state, contains('poi_1'));
      expect(tracker.isCollected('poi_1'), isTrue);

      tracker.toggleCollection('poi_1');

      expect(tracker.state, isNot(contains('poi_1')));
      expect(tracker.isCollected('poi_1'), isFalse);
    });
  });
}
