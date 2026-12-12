import 'dart:async';
import 'dart:math' as math;

import 'package:sensors_plus/sensors_plus.dart';

/// Counts deliberate movements, never equates movement with loss of focus.
class MovementService {
  StreamSubscription<UserAccelerometerEvent>? _sub;
  DateTime? _lastCounted;
  int count = 0;
  bool active = false;
  bool available = true;
  void Function(int)? onCount;

  // Ob nadaljevanju premora ohranimo skupno število premikov seje.
  void resetCount() {
    count = 0;
    _lastCounted = null;
  }

  void start({bool resetCount = true}) {
    stop();
    if (resetCount) this.resetCount();
    active = true;
    available = true;
    _sub =
        userAccelerometerEventStream(
          samplingPeriod: SensorInterval.normalInterval,
        ).listen(
          (event) {
            if (!active) return;
            final magnitude = math.sqrt(
              event.x * event.x + event.y * event.y + event.z * event.z,
            );
            final now = DateTime.now();
            // Threshold is a demo heuristic; calibrate on different devices.
            if (magnitude > 2.2 &&
                (_lastCounted == null ||
                    now.difference(_lastCounted!).inMilliseconds > 1800)) {
              _lastCounted = now;
              count++;
              onCount?.call(count);
            }
          },
          onError: (Object error) {
            available = false;
            active = false;
            onCount?.call(count);
          },
        );
  }

  void stop() {
    active = false;
    _sub?.cancel();
    _sub = null;
  }

  void dispose() => stop();
}
