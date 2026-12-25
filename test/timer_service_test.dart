import 'package:flutter_test/flutter_test.dart';
import 'package:notel/note_page/timer_service.dart';

void main() {
  test('stopwatch caps at 6 hours', () {
    final timer = TimerService.instance;
    timer.reset();
    timer.switchMode(TimerMode.stopwatch);
    expect(timer.mode, TimerMode.stopwatch);
    expect(TimerService.maxStopwatchSeconds, 6 * 3600);
    expect(timer.formattedTime, '00:00');
  });
}
