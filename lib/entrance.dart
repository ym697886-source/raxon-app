import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;

import 'aurora.dart' show kLime, kMidnight, kMidnightDeep;

// The entrance: the aperture. The same artwork, timing and easing as the web
// shell, rebuilt as a Flutter overlay so the Android app opens the same way.
// A lime point blooms into a circle that opens past the screen edges with the
// chart drawn inside it, the wordmark lands, then it opens onto whatever comes
// next, the sign-in screen or the app itself.
//
// It plays on every launch. Nothing is stored and nothing is read back, so
// there is no skip flag and no per-device memory of having seen it. A device
// that asks for reduced motion skips it, which is an accessibility setting and
// not a repeat visit.
//
// The overlay sits over the app's own first frame and never takes a tap, so
// there is no blank frame before it and the screen underneath is live from the
// start.

const double _totalMs = 1900;

// Design space: the artwork was drawn on a 390x844 canvas with the aperture
// centred at (195, 398) and the lockup's own centre at (195, 433).
const double _dw = 390, _dh = 844;
const double _apCx = 195, _lockCy = 433;
// Built once from the constants above: the chart's polyline, its segment
// lengths and its total length never change for the life of the process.
final List<List<double>> _pathPoints = _buildPathPoints();
final List<double> _segLengths = _buildSegLengths();
final double _pathLength = _segLengths.fold(0.0, (a, b) => a + b);
// The chart's grid is the same thirteen lines every frame, and for the
// continuous reading the lockup alpha it is drawn at never changes. It is
// recorded into a picture once and replayed, instead of building thirteen
// Paint objects and issuing thirteen draw calls per frame.
ui.Picture? _gridPicture;
double _gridPictureLo = -1;

ui.Picture _gridAt(double lo) {
  final cached = _gridPicture;
  if (cached != null && _gridPictureLo == lo) return cached;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  Paint stroke(double alpha, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = kLime.withValues(alpha: alpha * lo);
  for (final y in [228.0, 302.5, 377.0, 451.5, 526.0]) {
    canvas.drawLine(Offset(34, y), Offset(356, y), stroke(0.063, 2));
  }
  for (final x in [34.0, 98.4, 162.8, 227.2, 291.6, 356.0]) {
    canvas.drawLine(Offset(x, 228), Offset(x, 526), stroke(0.047, 2));
  }
  canvas.drawLine(const Offset(34, 526), const Offset(356, 526), stroke(0.133, 3));
  canvas.drawLine(const Offset(34, 228), const Offset(34, 526), stroke(0.086, 3));
  final picture = recorder.endRecording();
  _gridPicture = picture;
  _gridPictureLo = lo;
  return picture;
}


List<List<double>> _buildPathPoints() {
  final dx = _ball[0] - _pts[4][0];
  final dy = _ball[1] - _pts[4][1];
  final dl = math.sqrt(dx * dx + dy * dy);
  return [
    ..._pts,
    [_ball[0] - dx / dl * (_ballR + 2), _ball[1] - dy / dl * (_ballR + 2)],
  ];
}

List<double> _buildSegLengths() {
  final path = _pathPoints;
  final segs = <double>[];
  for (var i = 1; i < path.length; i++) {
    segs.add(math.sqrt(math.pow(path[i][0] - path[i - 1][0], 2) +
        math.pow(path[i][1] - path[i - 1][1], 2)));
  }
  return segs;
}

const double _floor = 526, _ballR = 17;

const List<List<double>> _pts = [
  [52, 520],
  [124, 428],
  [186, 468],
  [256, 372],
  [300, 330],
];
const List<double> _ball = [322, 302];

class _Frame {
  const _Frame(this.t, this.r, this.s, this.p, this.wm, this.rim, this.lo,
      this.dot, this.ring, this.echo, this.fo, this.bg);
  final double t, r, s, p, wm, rim, lo, dot, ring, echo, fo, bg;
}

// t = ms, r = aperture radius in design units (-1 means "past the edges"),
// s = lockup scale, p = how much of the line is drawn, wm = wordmark, rim = rim
// alpha, lo = lockup alpha, dot / ring / echo = the point and the rings left
// behind, fo = field alpha, bg = the midnight behind everything.
//
// Three tables, one per review variant. The shipped one is the base; the other
// two are softer readings of the same 1.9 seconds for the user to pick from.

// The shipped entrance.
const List<_Frame> _framesBase = [
  _Frame(0, 0, 0.46, 0, 0, 0, 1, 0, 0, 0, 1, 1),
  _Frame(170, 0, 0.46, 0, 0, 0, 1, 1, 0.55, 0, 1, 1),
  _Frame(282, 0, 0.46, 0.06, 0, 0.30, 1, 0.82, 0.22, 0, 1, 1),
  _Frame(524, 118, 0.46, 0.55, 0, 0.745, 1, 0, 0, 0, 1, 1),
  _Frame(852, 188, 0.70, 1, 1, 0.588, 1, 0, 0, 0, 1, 1),
  _Frame(1114, 330, 0.96, 1, 1, 0.333, 1, 0, 0, 0, 1, 1),
  _Frame(1310, -1, 0.96, 1, 0, 0, 0, 0, 0, 0.85, 0.35, 0.35),
  _Frame(1474, -1, 0.96, 1, 0, 0, 0, 0, 0, 0.7, 0, 0),
  _Frame(1703, -1, 0.96, 1, 0, 0, 0, 0, 0, 0.35, 0, 0),
  _Frame(1900, -1, 0.96, 1, 0, 0, 0, 0, 0, 0, 0, 0),
];

// Variant 1, softer light: a gentler bloom, a thinner line, the wordmark
// fading in rather than landing, and a longer dissolve.
const List<_Frame> _framesSoft = [
  _Frame(0, 0, 0.46, 0, 0, 0, 1, 0, 0, 0, 1, 1),
  _Frame(170, 0, 0.46, 0, 0, 0, 1, 0.9, 0.5, 0, 1, 1),
  _Frame(282, 0, 0.46, 0.05, 0, 0.2, 1, 0.75, 0.2, 0, 1, 1),
  _Frame(524, 118, 0.46, 0.5, 0, 0.55, 1, 0, 0, 0, 1, 1),
  _Frame(852, 188, 0.68, 1, 0.5, 0.45, 1, 0, 0, 0, 1, 1),
  _Frame(1114, 330, 0.94, 1, 1, 0.28, 1, 0, 0, 0, 1, 1),
  _Frame(1310, -1, 0.96, 1, 0.95, 0.1, 1, 0, 0, 0.5, 0.62, 0.62),
  _Frame(1474, -1, 0.96, 1, 0.7, 0, 1, 0, 0, 0.45, 0.32, 0.32),
  _Frame(1703, -1, 0.96, 1, 0.3, 0, 1, 0, 0, 0.25, 0.12, 0.12),
  _Frame(1900, -1, 0.96, 1, 0, 0, 1, 0, 0, 0, 0, 0),
];

// Variant 2, lighter movement: the opening beats lifted so it is already
// moving at 90ms, and a small overshoot on the lockup so it settles instead of
// stopping dead.
const List<_Frame> _framesLight = [
  _Frame(0, 0, 0.46, 0, 0, 0, 1, 0.6, 0.35, 0, 1, 1),
  _Frame(90, 0, 0.46, 0, 0, 0.12, 1, 1, 0.5, 0, 1, 1),
  _Frame(180, 40, 0.50, 0.08, 0, 0.3, 1, 0.7, 0.2, 0, 1, 1),
  _Frame(420, 150, 0.60, 0.5, 0, 0.6, 1, 0, 0, 0, 1, 1),
  _Frame(760, 230, 0.86, 1, 0.7, 0.5, 1, 0, 0, 0, 1, 1),
  _Frame(1020, 330, 1.0, 1, 1, 0.3, 1, 0, 0, 0, 1, 1),
  _Frame(1200, -1, 0.99, 1, 1, 0.12, 1, 0, 0, 0.6, 0.55, 0.55),
  _Frame(1400, -1, 0.96, 1, 0.8, 0, 1, 0, 0, 0.6, 0.2, 0.2),
  _Frame(1650, -1, 0.96, 1, 0.4, 0, 1, 0, 0, 0.3, 0.06, 0.06),
  _Frame(1900, -1, 0.96, 1, 0, 0, 1, 0, 0, 0, 0, 0),
];

/// Which reading of the entrance to draw. [base] is the shipped one.
/// [continuous] is the candidate: the soft-light look with one unbroken
/// movement, no shared keyframe times to stop at.
enum EntranceStyle { base, softLight, lightMotion, continuous }

List<_Frame> _framesFor(EntranceStyle style) => switch (style) {
      EntranceStyle.base => _framesBase,
      EntranceStyle.softLight => _framesSoft,
      EntranceStyle.lightMotion => _framesLight,
      // The continuous candidate does not use a keyframe table at all; this
      // table is only here so the map below stays exhaustive.
      EntranceStyle.continuous => _framesSoft,
    };

class _State {
  _State(this.r, this.s, this.p, this.wm, this.rim, this.lo, this.dot,
      this.ring, this.echo, this.fo, this.bg);
  final double r, s, p, wm, rim, lo, dot, ring, echo, fo, bg;
}

// A monotone cubic through the keyframes (Fritsch-Carlson). The curve carries
// its velocity through every keyframe instead of easing to a stop at each one,
// which is what made the earlier per-segment easing read as a series of small
// steps rather than one continuous move.
class _Curve {
  _Curve(this.xs, this.ys, this.ms);
  final List<double> xs, ys, ms;
}

List<double> _slopes(List<double> xs, List<double> ys) {
  final n = xs.length;
  final d = List<double>.filled(n - 1, 0);
  final m = List<double>.filled(n, 0);
  for (var i = 0; i < n - 1; i++) {
    d[i] = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]);
  }
  m[0] = d[0];
  m[n - 1] = d[n - 2];
  for (var i = 1; i < n - 1; i++) {
    m[i] = (d[i - 1] + d[i]) / 2;
  }
  for (var i = 0; i < n - 1; i++) {
    if (d[i] == 0) {
      m[i] = 0;
      m[i + 1] = 0;
      continue;
    }
    final a = m[i] / d[i], b = m[i + 1] / d[i];
    final q = a * a + b * b;
    if (q > 9) {
      final k = 3 / math.sqrt(q);
      m[i] = k * a * d[i];
      m[i + 1] = k * b * d[i];
    }
  }
  return m;
}

class _Timeline {
  _Timeline(List<_Frame> frames)
      : xs = frames.map((f) => f.t).toList(),
        curves = <List<double>>[
          frames.map((f) => f.r).toList(),
          frames.map((f) => f.s).toList(),
          frames.map((f) => f.p).toList(),
          frames.map((f) => f.wm).toList(),
          frames.map((f) => f.rim).toList(),
          frames.map((f) => f.lo).toList(),
          frames.map((f) => f.dot).toList(),
          frames.map((f) => f.ring).toList(),
          frames.map((f) => f.echo).toList(),
          frames.map((f) => f.fo).toList(),
          frames.map((f) => f.bg).toList(),
        ].map((ys) => _Curve(frames.map((f) => f.t).toList(), ys,
            _slopes(frames.map((f) => f.t).toList(), ys))).toList();

  final List<double> xs;
  final List<_Curve> curves;

  _State at(double ms) {
    var j = 0;
    while (j < xs.length - 2 && ms > xs[j + 1]) {
      j++;
    }
    final h = xs[j + 1] - xs[j];
    final u = h == 0 ? 0.0 : ((ms - xs[j]) / h).clamp(0.0, 1.0);
    final u2 = u * u, u3 = u2 * u;
    final h00 = 2 * u3 - 3 * u2 + 1, h10 = u3 - 2 * u2 + u;
    final h01 = -2 * u3 + 3 * u2, h11 = u3 - u2;
    double at(int i) {
      final c = curves[i];
      return h00 * c.ys[j] + h10 * h * c.ms[j] + h01 * c.ys[j + 1] + h11 * h * c.ms[j + 1];
    }

    return _State(at(0), at(1), at(2), at(3), at(4), at(5), at(6), at(7), at(8),
        at(9), at(10));
  }
}

final Map<EntranceStyle, _Timeline> _timelines = {
  for (final s in EntranceStyle.values)
    if (s != EntranceStyle.continuous) s: _Timeline(_framesFor(s)),
};

// --- The continuous candidate ---------------------------------------------
//
// Every property gets its own window on the 1.9 s timeline and the windows
// overlap, so the scene never waits for one element to finish before the next
// begins. There are no shared keyframe times left to stop at: the aperture
// radius is a single 1.15 s move from closed to past the edges, and each
// element starts while the one before it is still travelling.
//
// The easing is smootherstep, which is C2: velocity and acceleration are both
// continuous, so a window hands over to the next without a visible jolt. A
// property only rests at the two ends of its own window; the scene as a whole
// is moving from the first millisecond to the last.

double _smoother(double u) => u * u * u * (u * (u * 6 - 15) + 10);

double _ramp(double t, double a, double b, double from, double to) {
  if (t <= a) return from;
  if (t >= b) return to;
  return from + (to - from) * _smoother((t - a) / (b - a));
}

/// Runs [stages] in order, each stage [startMs, endMs, target] carrying on
/// from where the previous one ended.
double _seq(double t, double from, List<List<double>> stages) {
  var v = from;
  for (final st in stages) {
    v = _ramp(t, st[0], st[1], v, st[2]);
  }
  return v;
}

// Timings, all in ms of the same 1.9 s:
//   dot   0-120 bloom, 120-340 fade
//   ring  30-290 out, 290-540 fade
//   r     90-1600 the aperture opens, one move, no interior stop
//   rim   130-400 rise, 400-1600 fall
//   p     140-900 the chart draws
//   s     300-1080 lockup grows to 0.975, 1080-1260 settles to 0.96
//   wm    500-1060 wordmark in, 1180-1640 out with the dissolve
//   echo  1200-1460 in, 1460-1900 out
//   fo    1220-1580 the field clears
//   bg    1280-1680 the midnight clears
_State _continuousAt(double ms) {
  final dot = _seq(ms, 0, [[0, 120, 1], [120, 340, 0]]);
  final ring = _seq(ms, 0, [[30, 290, 0.62], [290, 540, 0]]);
  final r = _seq(ms, 0, [[90, 1600, 560]]);
  final rim = _seq(ms, 0, [[130, 400, 0.50], [400, 1600, 0]]);
  final p = _seq(ms, 0, [[140, 900, 1]]);
  final s = _seq(ms, 0.46, [[300, 1080, 0.975], [1080, 1260, 0.96]]);
  final wm = _seq(ms, 0, [[500, 1060, 1], [1180, 1640, 0]]);
  final echo = _seq(ms, 0, [[1200, 1460, 0.85], [1460, 1900, 0]]);
  final fo = _seq(ms, 1, [[1220, 1580, 0]]);
  final bg = _seq(ms, 1, [[1280, 1680, 0]]);
  return _State(r, s, p, wm, rim, 1, dot, ring, echo, fo, bg);
}

_State _stateAt(EntranceStyle style, double ms) =>
    style == EntranceStyle.continuous ? _continuousAt(ms) : _timelines[style]!.at(ms);

/// The entrance overlay. Wraps the whole app so it paints over the first real
/// frame, plays once, then takes itself away.
class EntranceOverlay extends StatefulWidget {
  const EntranceOverlay({
    super.key,
    required this.child,
    this.style = EntranceStyle.continuous,
    this.ready = true,
  });
  final Widget child;
  final EntranceStyle style;

  /// Whether what sits behind the overlay is finished being built. The
  /// overlay's last frame is fully transparent, so holding it after the
  /// timeline ends costs nothing on screen; what it buys is that the screen
  /// underneath is never constructed in front of the user at the moment the
  /// entrance clears.
  final bool ready;
  @override
  State<EntranceOverlay> createState() => _EntranceOverlayState();
}

class _EntranceOverlayState extends State<EntranceOverlay>
    with SingleTickerProviderStateMixin {
  static const _preview = bool.fromEnvironment('ENTRANCE_PREVIEW');
  // Review builds only: --dart-define=ENTRANCE_FORCE_WEB=true makes this
  // overlay play in a browser build so the widget itself can be filmed. Never
  // set in a shipped build; the site keeps its own shell.
  static const _forceWeb = bool.fromEnvironment('ENTRANCE_FORCE_WEB');

  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  bool _show = false;
  EntranceStyle? _style;
  bool _waitingForApp = false;
  Timer? _safety;

  @override
  void initState() {
    super.initState();
    // A preview build (--dart-define=ENTRANCE_PREVIEW=true, never shipped) can
    // freeze the entrance at ?entranceMs=<ms> so a still can be taken at an
    // exact point on the timeline.
    if (_preview) {
      final ms = double.tryParse(Uri.base.queryParameters['entranceMs'] ?? '');
      _show = true;
      _style = _styleFor(Uri.base.queryParameters['variant']);
      _c.value = ((ms ?? 0).clamp(0.0, _totalMs)) / _totalMs;
      _c.stop();
      return;
    }
    // On the web the page shell plays this entrance itself, before Flutter has
    // even painted. Running this one there too would play it twice, so the app
    // leaves the web alone and only the packaged apps get it.
    if (kIsWeb && !_forceWeb) return;
    // Reduced motion is an accessibility setting, not a repeat visit: it skips
    // the entrance outright, exactly as the web shell does.
    final reduce =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (reduce) return;
    _show = true;
    // The entrance used to start on the same frame the app did, so its first
    // beats competed with the engine's own start-up: the first presented frame,
    // shader setup, the first text layout. On a weak phone that reads as a
    // stall in the opening move. The timeline now waits for a frame to be
    // presented and draws the scene once offscreen before it starts moving.
    WidgetsBinding.instance.addPostFrameCallback((_) => _startWhenWarm());
  }

  Future<void> _startWhenWarm() async {
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) return;
    await _warmUp();
    if (!mounted) return;
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _hideWhenAppIsReady();
    });
    _c.forward();
  }

  /// Draws the entrance's opening frame once, offscreen, so the text layout,
  /// the paths and the paints it uses are built before the first visible
  /// frame of the animation rather than during it.
  Future<void> _warmUp() async {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _EntrancePainter(0, _style ?? widget.style).paint(canvas, box.size);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(
        box.size.width.ceil().clamp(1, 4096),
        box.size.height.ceil().clamp(1, 4096),
      );
      image.dispose();
    } finally {
      picture.dispose();
    }
  }

  @override
  void didUpdateWidget(covariant EntranceOverlay old) {
    super.didUpdateWidget(old);
    if (widget.ready && _waitingForApp) _hideWhenAppIsReady();
  }

  /// The timeline has finished. If the screen behind it is still being built,
  /// the overlay stays mounted on its transparent last frame until it is not,
  /// so the sign-in is never assembled in front of the user. The safety timer
  /// means a stuck boot cannot leave the overlay on top forever.
  void _hideWhenAppIsReady() {
    if (!mounted || !_show) return;
    if (!widget.ready) {
      _waitingForApp = true;
      _safety ??= Timer(const Duration(seconds: 6), () {
        if (mounted && _show) setState(() => _show = false);
      });
      return;
    }
    _waitingForApp = false;
    _safety?.cancel();
    _safety = null;
    setState(() => _show = false);
  }

  @override
  void dispose() {
    _safety?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (_show)
              IgnorePointer(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, __) => _EntranceLayers(
                    ms: _c.value * _totalMs,
                    style: _style ?? widget.style,
                  ),
                ),
              ),
          ],
        ),
      );
}

/// One still of the entrance at [ms], over [child]. Used to review the entrance
/// frame by frame; the app itself uses [EntranceOverlay].
@visibleForTesting
class EntranceStill extends StatelessWidget {
  const EntranceStill(
      {super.key,
      required this.ms,
      required this.child,
      this.style = EntranceStyle.base});
  final double ms;
  final Widget child;
  final EntranceStyle style;
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            IgnorePointer(child: _EntranceLayers(ms: ms, style: style)),
          ],
        ),
      );
}

EntranceStyle _styleFor(String? v) => switch (v) {
      '1' => EntranceStyle.softLight,
      '2' => EntranceStyle.lightMotion,
      '3' => EntranceStyle.continuous,
      _ => EntranceStyle.base,
    };

/// The entrance drawn as separate layers, each with its own repaint boundary
/// and a painter that only reports a repaint when the values it draws actually
/// changed. Both the overlay and the review stills go through this, so the
/// golden frames compare exactly what ships.
class _EntranceLayers extends StatelessWidget {
  const _EntranceLayers({required this.ms, required this.style});
  final double ms;
  final EntranceStyle style;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          for (final part in _Part.values)
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _EntrancePainter(ms, style, part)),
              ),
            ),
        ],
      );
}

/// The overlay is painted in parts, each in its own repaint boundary, so a
/// part that is not changing is not rebuilt: the midnight is still while the
/// aperture opens, the echoes are absent while the chart draws. The parts are
/// stacked in the same order they were painted in as one pass, and each one
/// paints exactly the pixels it painted before.
enum _Part { bg, field, rim, echo, dot }

class _EntrancePainter extends CustomPainter {
  _EntrancePainter(this.ms, this.style, [this.part]);
  final double ms;
  final EntranceStyle style;
  final _Part? part;

  @override
  void paint(Canvas canvas, Size size) {
    final st = _stateAt(style, ms);
    final soft = style != EntranceStyle.base;
    final k = math.min(size.width / _dw, size.height / _dh);
    final fit = k > 0 ? k : 1.0;
    final centre = Offset(size.width / 2, size.height / 2 - 24 * fit);
    final rect = Offset.zero & size;
    final radius = (st.r < 0 ? _rEnd(size, fit) : st.r * fit);

    // The midnight behind everything, fading away at the end.
    if ((part == null || part == _Part.bg) && st.bg > 0.001) {
      canvas.drawRect(rect, Paint()..color = kMidnightDeep.withValues(alpha: st.bg));
    }

    // The field, clipped to the aperture, with the artwork inside it.
    if ((part == null || part == _Part.field) && st.fo > 0.001 && radius > 0) {
      // The field only needs its own offscreen layer once it starts fading:
      // for the first 1.2 s of the entrance the alpha is 1 and a saveLayer is
      // a pure passthrough, so the whole screen-sized layer is skipped.
      final fading = st.fo < 0.999;
      if (fading) {
        canvas.saveLayer(rect, Paint()..color = Colors.white.withValues(alpha: st.fo));
      }
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: centre, radius: radius)));
      canvas.drawRect(rect, Paint()..color = kMidnight);
      _lockup(canvas, centre, fit * st.s, st);
      canvas.restore();
      if (fading) canvas.restore();
    }

    // The rim of the aperture, lit.
    if ((part == null || part == _Part.rim) && st.rim > 0.001 && radius > 0) {
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * fit
          ..color = kLime.withValues(alpha: st.rim)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, (soft ? 12 : 7) * fit),
      );
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * fit
          ..color = kLime.withValues(alpha: st.rim * 0.9),
      );
    }

    // The two faint rings that stay for a beat over the screen underneath.
    if ((part == null || part == _Part.echo) && st.echo > 0.001) {
      canvas.drawCircle(
        centre,
        352 * fit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * fit
          ..color = kLime.withValues(alpha: 0.1 * st.echo),
      );
      canvas.drawCircle(
        centre,
        392 * fit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * fit
          ..color = kLime.withValues(alpha: 0.063 * st.echo),
      );
    }

    // A faint ring trailing the aperture, so the opening never reads as a
    // shape arriving and stopping. It is painted in the echo part so the order
    // over the echoes is the order the single pass used.
    if ((part == null || part == _Part.echo) &&
        style == EntranceStyle.lightMotion &&
        radius > 0 &&
        st.fo > 0.2) {
      final prev = _stateAt(style, math.max(0, ms - 80));
      final pr = (prev.r < 0 ? _rEnd(size, fit) : prev.r * fit);
      if (pr > 1) {
        canvas.drawCircle(
          centre,
          pr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * fit
            ..color = kLime.withValues(alpha: 0.12 * st.rim),
        );
      }
    }

    // The point it all starts from, and the first ring off it.
    if ((part == null || part == _Part.dot) && st.dot > 0.001) {
      final r = 11 * fit * st.dot;
      canvas.drawCircle(
        centre,
        r,
        Paint()
          ..color = kLime.withValues(alpha: (soft ? 0.24 : 0.35) * st.dot)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, (soft ? 22 : 14) * fit),
      );
      canvas.drawCircle(centre, r, Paint()..color = kLime.withValues(alpha: st.dot));
    }
    if ((part == null || part == _Part.dot) && st.ring > 0.001) {
      canvas.drawCircle(
        centre,
        27 * fit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * fit
          ..color = kLime.withValues(alpha: 0.216 * st.ring),
      );
    }
  }

  double _rEnd(Size size, double fit) =>
      (math.sqrt(size.width * size.width + size.height * size.height) / 2 + 80) / fit;

  // The chart, the wordmark and the grid, drawn in the 390x844 design space and
  // anchored so the artwork's centre (195, 433) sits on the aperture centre.
  void _lockup(Canvas canvas, Offset centre, double scale, _State st) {
    final lo = st.lo;
    final soft = style != EntranceStyle.base;
    if (lo <= 0.001) return;
    canvas.save();
    canvas.translate(centre.dx - _apCx * scale, centre.dy - _lockCy * scale);
    canvas.scale(scale);

    canvas.drawPicture(_gridAt(lo));

    final drawn = _tip(st.p);
    if (drawn.length > 1) {
      final last = drawn.last;
      final area = Path()..moveTo(drawn.first[0], drawn.first[1]);
      for (var i = 1; i < drawn.length; i++) {
        area.lineTo(drawn[i][0], drawn[i][1]);
      }
      area
        ..lineTo(last[0], _floor)
        ..lineTo(drawn.first[0], _floor)
        ..close();
      canvas.drawPath(area, Paint()..color = kLime.withValues(alpha: 0.157 * lo));

      final line = Path()..moveTo(drawn.first[0], drawn.first[1]);
      for (var i = 1; i < drawn.length; i++) {
        line.lineTo(drawn[i][0], drawn[i][1]);
      }
      final width = style == EntranceStyle.base ? 8.0 : 5.5;
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = kLime.withValues(alpha: lo);
      if (soft) {
        // A slightly softened edge rather than a hard vector line.
        canvas.drawPath(
          line,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * 1.9
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = kLime.withValues(alpha: 0.35 * lo)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
        );
      }
      canvas.drawPath(line, stroke);

      final atCrest = st.p >= 0.999;
      final bx = atCrest ? _ball[0] : last[0];
      final by = atCrest ? _ball[1] : last[1];
      canvas.drawCircle(
        Offset(bx, by),
        _ballR * (0.42 + 0.58 * st.p),
        Paint()..color = kLime.withValues(alpha: lo),
      );
    }

    if (st.wm > 0.001) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'RAXON',
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: 46,
            fontWeight: FontWeight.w700,
            letterSpacing: 9.2,
            color: kLime.withValues(alpha: st.wm * lo),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      tp.paint(canvas, Offset(199.6 - tp.width / 2, 629 - baseline));
    }

    canvas.restore();
  }

  // The line is drawn up to p of its own length; the ball rides the tip and
  // only settles at the crest once the line has arrived there.
  //
  // The polyline and its segment lengths depend only on the artwork's own
  // constants, so they are built once instead of on every frame: this used to
  // allocate a fresh list of points and a square root per segment sixty times
  // a second, on the main thread, for a path that never changes.
  List<List<double>> _tip(double p) {
    final path = _pathPoints;
    final segs = _segLengths;
    final total = _pathLength;
    final target = total * p.clamp(0.0, 1.0);
    final out = <List<double>>[path.first];
    var acc = 0.0;
    for (var j = 0; j < segs.length; j++) {
      final a = path[j], b = path[j + 1];
      if (acc + segs[j] <= target) {
        out.add(b);
        acc += segs[j];
      } else {
        final f = segs[j] == 0 ? 0.0 : (target - acc) / segs[j];
        out.add([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
        return out;
      }
    }
    return out;
  }

  List<List<double>> _path() => _pathPoints;

  @override
  bool shouldRepaint(covariant _EntrancePainter old) {
    if (old.style != style) return true;
    if (old.ms == ms) return false;
    final which = part;
    if (which == null) return true;
    final a = _stateAt(style, old.ms);
    final b = _stateAt(style, ms);
    return switch (which) {
      _Part.bg => a.bg != b.bg,
      _Part.field =>
        a.fo != b.fo || a.r != b.r || a.s != b.s || a.p != b.p ||
            a.wm != b.wm || a.lo != b.lo,
      _Part.rim => a.rim != b.rim || a.r != b.r,
      _Part.echo => a.echo != b.echo || a.rim != b.rim,
      _Part.dot => a.dot != b.dot || a.ring != b.ring,
    };
  }
}
