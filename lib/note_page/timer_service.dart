import 'dart:async';
import 'package:flutter/material.dart';

enum TimerMode { countdown, stopwatch }

/// Global timer manager so timer keeps counting even when bottom sheet is closed.
class TimerService extends ChangeNotifier {
  TimerService._();
  static final TimerService instance = TimerService._();

  static const int maxStopwatchSeconds = 6 * 3600; // 6 hours cap

  TimerMode _mode = TimerMode.countdown;
  TimerMode get mode => _mode;

  int _setMinutes = 1;
  int get setMinutes => _setMinutes;

  int _setSeconds = 0;
  int get setSeconds => _setSeconds;

  int _remainingSeconds = 60;
  int get remainingSeconds => _remainingSeconds;

  bool _running = false;
  bool get running => _running;

  bool _finished = false;
  bool get finished => _finished;

  Timer? _ticker;

  int get totalSet => _setMinutes * 60 + _setSeconds;

  double? get progress => _mode == TimerMode.countdown && totalSet > 0
      ? _remainingSeconds / totalSet
      : null;

  String get formattedTime {
    final h = _remainingSeconds ~/ 3600;
    final m = (_remainingSeconds % 3600) ~/ 60;
    final s = _remainingSeconds % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void start() {
    if (_running) return;
    if (_finished) reset();
    if (_mode == TimerMode.countdown && _remainingSeconds <= 0) {
      _finished = true;
      _running = false;
      _ticker?.cancel();
      notifyListeners();
      return;
    }
    _running = true;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_mode == TimerMode.countdown) {
        if (_remainingSeconds > 0) {
          _remainingSeconds--;
          if (_remainingSeconds == 0) {
            _finished = true;
            _running = false;
            _ticker?.cancel();
          }
        } else {
          _finished = true;
          _running = false;
          _ticker?.cancel();
        }
      } else {
        if (_remainingSeconds < maxStopwatchSeconds) {
          _remainingSeconds++;
        } else {
          _finished = true;
          _running = false;
          _ticker?.cancel();
        }
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void pause() {
    _ticker?.cancel();
    _running = false;
    notifyListeners();
  }

  void reset() {
    _ticker?.cancel();
    _running = false;
    _finished = false;
    _remainingSeconds = _mode == TimerMode.countdown ? totalSet : 0;
    notifyListeners();
  }

  void switchMode(TimerMode mode) {
    _ticker?.cancel();
    _mode = mode;
    _running = false;
    _finished = false;
    _remainingSeconds = mode == TimerMode.countdown ? totalSet : 0;
    notifyListeners();
  }

  void setTime(int minutes, int seconds) {
    _setMinutes = minutes;
    _setSeconds = seconds;
    if (!_running) {
      _remainingSeconds = minutes * 60 + seconds;
      _finished = false;
    }
    notifyListeners();
  }

  void setPreset(int minutes) {
    _setMinutes = minutes;
    _setSeconds = 0;
    _remainingSeconds = minutes * 60;
    _finished = false;
    notifyListeners();
  }
}
