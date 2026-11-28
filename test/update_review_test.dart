import 'package:ciftapp/core/services/review_service.dart';
import 'package:ciftapp/core/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UpdateService', () {
    test('compares versions part by part', () {
      expect(UpdateService.compare('1.0.1', '1.0.2'), -1);
      expect(UpdateService.compare('1.0.10', '1.0.9'), 1);
      expect(UpdateService.compare('1.0', '1.0.0'), 0);
      expect(UpdateService.compare('1.0.1+8', '1.0.1'), 0);
    });

    test('status from latest and minimum versions', () {
      UpdateStatus s(String latest, String minimum) =>
          UpdateService.statusFor(current: '1.0.1', latest: latest, minimum: minimum);
      expect(s('', ''), UpdateStatus.none);
      expect(s('1.0.1', ''), UpdateStatus.none);
      expect(s('1.0.2', ''), UpdateStatus.optional);
      expect(s('1.0.3', '1.0.1'), UpdateStatus.optional);
      expect(s('1.0.3', '1.0.2'), UpdateStatus.required);
    });
  });

  group('ReviewService', () {
    final now = DateTime(2026, 11, 28);

    test('not before the 3rd memory', () {
      expect(ReviewService.isDue(memoryCount: 2, lastAsked: null, now: now), isFalse);
      expect(ReviewService.isDue(memoryCount: 3, lastAsked: null, now: now), isTrue);
    });

    test('again every 7 days', () {
      bool due(int daysAgo) => ReviewService.isDue(
          memoryCount: 5, lastAsked: now.subtract(Duration(days: daysAgo)), now: now);
      expect(due(6), isFalse);
      expect(due(7), isTrue);
    });
  });
}
