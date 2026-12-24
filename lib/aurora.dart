import 'dart:math' as math;
import 'dart:ui' show PathMetric;
import 'package:flutter/material.dart';

// Approved palette, kept in one place so the aurora and the app theme cannot
// drift apart. main_connected.dart aliases these into its own constants.
const kMidnight = Color(0xFF0A1020); // the field, everywhere
const kMidnightDeep = Color(0xFF050914); // only behind an opening circle
const kPanel = Color(0xFF111828); // cards and sheets on the field
const kLime = Color(0xFFE9FF41);
const kMint = Color(0xFFD5DAE1);
const kMutedText = Color(0xFFB4BCCA); // lifted twice: #8B9099 -> #9BA4B6 -> here

/// True while the entrance is over the screen. The aurora holds its drift then:
/// nothing of it is visible behind the entrance, and the frames that have to
/// stay light are the entrance's. The screen behind is mounted and painted from
/// the first frame either way, so it is ready the moment the entrance lifts.
final ValueNotifier<bool> screenCovered = ValueNotifier<bool>(false);

// Direction B, the approved background: one wide lime band drifting across the
// field on a 20 second loop, a slower second band underneath so the light never
// repeats in an obvious rhythm, and a still wash behind the mark. Everything is
// painted, nothing is an image, so it costs one repaint and no network.
class AuroraBackdrop extends StatefulWidget {
  const AuroraBackdrop({super.key, required this.child});
  final Widget child;
  @override
  State<AuroraBackdrop> createState() => _AuroraBackdropState();
}

class _AuroraBackdropState extends State<AuroraBackdrop>
    with SingleTickerProviderStateMixin {
  // A preview build (--dart-define=AURORA_PREVIEW=true, never shipped) can
  // freeze the loop at ?auroraT=<seconds> so a still can be taken at an exact
  // point on the path.
  static const _preview = bool.fromEnvironment('AURORA_PREVIEW');

  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 20))
    ..repeat();

  @override
  void initState() {
    super.initState();
    if (_preview) {
      final t = double.tryParse(Uri.base.queryParameters['auroraT'] ?? '');
      if (t != null) {
        _c.stop();
        _c.value = ((t % 20) + 20) % 20 / 20;
      }
    }
    // The drift is the only work this screen does every frame, so it is the one
    // thing held while the entrance covers it.
    screenCovered.addListener(_applyCovered);
    _applyCovered();
  }

  void _applyCovered() {
    if (_preview) return;
    if (screenCovered.value) {
      if (_c.isAnimating) _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    screenCovered.removeListener(_applyCovered);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(painter: _AuroraPainter(_c.value)),
          ),
          widget.child,
        ],
      );
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = kMidnight);

    // One soft lime orb, its bright core about half the screen wide and the
    // whole lit footprint, haloes included, about a quarter of the screen's
    // area. It walks the four corners of the field on a loop, bottom right, up
    // to top right, across to top left, down to bottom left, then back, on a
    // rounded track so it turns instead of snapping. The field itself stays
    // midnight: the light is a single lit point, not a wash.
    final box = Rect.fromLTRB(size.width * 0.12, size.height * 0.13,
        size.width * 0.88, size.height * 0.87);
    _orb(canvas,
        centre: _cornerWalk(size, box, t),
        radius: size.width * 0.235,
        alpha: 0.62);

    // The column the copy, the fields and the button sit in stays midnight, so
    // the heading and the labels read cleanly as the orb passes behind them.
    final scrim = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.47),
      width: size.width * 0.98,
      height: size.height * 0.66,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            kMidnight.withValues(alpha: 0.55),
            kMidnight.withValues(alpha: 0.38),
            kMidnight.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(scrim),
    );
  }

  // The travel track: a rounded rectangle through the four corners, walked from
  // the bottom right corner clockwise. Each side is eased with a sine curve, so
  // the light slows into a corner, turns on the rounded corner and picks up
  // again instead of snapping. The path and its corner distances are computed
  // once per size and reused every frame.
  static Path? _track;
  static Size? _trackSize;
  static List<double>? _stops;
  static PathMetric? _metric;

  Offset _cornerWalk(Size size, Rect box, double t) {
    if (_track == null || _trackSize != size) {
      final r = math.min(size.width, size.height) * 0.16;
      final path = Path()
        ..moveTo(box.right, box.bottom - r)
        ..lineTo(box.right, box.top + r)
        ..arcToPoint(Offset(box.right - r, box.top), radius: Radius.circular(r))
        ..lineTo(box.left + r, box.top)
        ..arcToPoint(Offset(box.left, box.top + r), radius: Radius.circular(r))
        ..lineTo(box.left, box.bottom - r)
        ..arcToPoint(Offset(box.left + r, box.bottom), radius: Radius.circular(r))
        ..lineTo(box.right - r, box.bottom)
        ..arcToPoint(Offset(box.right, box.bottom - r),
            radius: Radius.circular(r))
        ..close();
      final side = box.height - 2 * r;
      final across = box.width - 2 * r;
      final arc = math.pi / 2 * r;
      final c1 = side + arc / 2;
      final c2 = c1 + arc / 2 + across + arc / 2;
      final c3 = c2 + arc / 2 + side + arc / 2;
      final total = c3 + arc / 2 + across + arc / 2;
      _track = path;
      _trackSize = size;
      _metric = path.computeMetrics().first;
      _stops = <double>[0, c1, c2, c3, total];
    }
    final stops = _stops!;
    final total = stops[4];
    final u = ((t % 1) + 1) % 1 * total;
    var leg = 0;
    while (leg < 3 && u > stops[leg + 1]) {
      leg++;
    }
    final len = stops[leg + 1] - stops[leg];
    final f = len <= 0 ? 0.0 : ((u - stops[leg]) / len).clamp(0.0, 1.0);
    final eased = 0.5 - 0.5 * math.cos(math.pi * f);
    final d = (stops[leg] + len * eased).clamp(0.0, total);
    final tangent = _metric!.getTangentForOffset(d);
    return tangent?.position ?? box.center;
  }

  void _orb(
    Canvas canvas, {
    required Offset centre,
    required double radius,
    required double alpha,
  }) {
    // Soft edge: a bright core that fades through two haloes to nothing.
    final glow = Rect.fromCircle(center: centre, radius: radius * 2.9);
    canvas.drawCircle(
      centre,
      radius * 2.9,
      Paint()
        ..shader = RadialGradient(
          colors: [
            kLime.withValues(alpha: alpha),
            kLime.withValues(alpha: alpha * 0.55),
            kLime.withValues(alpha: alpha * 0.16),
            kLime.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.28, 0.58, 1.0],
        ).createShader(glow),
    );
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) => old.t != t;
}

// The approved language switch: small, quiet, in the corner, muted grey with
// lime only on the word that is active. It is a widget rather than anything in
// the web shell because it has to drive the app's own language state; the
// Directionality it sits in flips the order of the two words for each language.
class LangPill extends StatelessWidget {
  const LangPill({super.key, required this.english, required this.onTap});
  final bool english;
  final VoidCallback onTap;

  Widget _word(String text, bool active) => Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          letterSpacing: 0.4,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: active ? kLime : kMutedText,
        ),
      );

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: english ? 'التبديل إلى العربية' : 'Switch to English',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: Colors.white.withValues(alpha: 0.085)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _word('عربي', !english),
                const SizedBox(width: 7),
                _word('EN', english),
              ],
            ),
          ),
        ),
      );
}
