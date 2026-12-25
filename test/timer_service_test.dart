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

  test('zero-duration countdown finishes immediately', () {
    final timer = TimerService.instance;
    timer.switchMode(TimerMode.countdown);
    timer.setTime(0, 0);

    timer.start();

    expect(timer.finished, isTrue);
    expect(timer.running, isFalse);
  });

  test('countdown finishes on the tick that reaches zero', () async {
    final timer = TimerService.instance;
    timer.switchMode(TimerMode.countdown);
    timer.setTime(0, 1);

    timer.start();
    await Future<void>.delayed(const Duration(seconds: 1));

    expect(timer.remainingSeconds, 0);
    expect(timer.finished, isTrue);
    expect(timer.running, isFalse);
  });
}
