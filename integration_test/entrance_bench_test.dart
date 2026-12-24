import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:raxon/entrance.dart';

/// Measures the entrance on a real device or emulator: the frame timings the
/// engine reports while the 1.9 s entrance plays, so the app's longest frame
/// gap and average frame rate are numbers rather than assumptions.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('entrance frame timing', (tester) async {
    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> t) => timings.addAll(t);
    SchedulerBinding.instance.addTimingsCallback(collect);

    await tester.pumpWidget(
      const EntranceOverlay(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(backgroundColor: Color(0xFF0A1020)),
        ),
      ),
    );

    // Let the whole entrance play, plus a little of what comes after.
    final started = DateTime.now();
    while (DateTime.now().difference(started).inMilliseconds < 3000) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    SchedulerBinding.instance.removeTimingsCallback(collect);

    final buildGaps = timings.map((t) => t.buildDuration.inMicroseconds / 1000.0).toList();
    final spans = timings.map((t) => t.totalSpan.inMicroseconds / 1000.0).toList();
    if (spans.isEmpty) {
      debugPrint('ENTRANCE_BENCH frames=0 (no timings reported)');
      return;
    }
    spans.sort();
    buildGaps.sort();
    final worst = spans.last;
    final p95 = spans[(spans.length * 0.95).floor().clamp(0, spans.length - 1)];
    final mean = spans.reduce((a, b) => a + b) / spans.length;
    final over50 = spans.where((s) => s >= 50).length;
    final over100 = spans.where((s) => s >= 100).length;
    debugPrint('ENTRANCE_BENCH frames=${spans.length} '
        'mean_ms=${mean.toStringAsFixed(1)} '
        'p95_ms=${p95.toStringAsFixed(1)} '
        'worst_ms=${worst.toStringAsFixed(1)} '
        'over50ms=$over50 over100ms=$over100 '
        'avg_fps=${(1000 / mean).toStringAsFixed(1)} '
        'worst_build_ms=${buildGaps.last.toStringAsFixed(1)}');
  });
}
