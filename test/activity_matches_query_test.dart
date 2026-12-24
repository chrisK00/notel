import 'package:flutter_test/flutter_test.dart';
import 'package:notel/activity_log/activity_matches_query.dart';

void main() {
  test('matches all activity variants by a partial case-insensitive query', () {
    for (final activity in ['zoloft', 'zo', 'zo25', 'zo']) {
      expect(activityMatchesQuery(activity, 'zo'), isTrue);
    }
    expect(activityMatchesQuery('running', 'zo'), isFalse);
  });

  test('supports wildcard action searches in the calendar', () {
    expect(activityMatchesQuery('start zo 50mg', '*start* zo 50mg'), isTrue);
    expect(activityMatchesQuery('stop zo 50mg', '*start* zo 50mg'), isFalse);
    expect(activityMatchesQuery('start zo 50mg', 'start*zo'), isTrue);
  });
}
