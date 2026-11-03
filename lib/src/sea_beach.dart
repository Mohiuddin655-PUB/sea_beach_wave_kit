import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show Image, PictureRecorder;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

/// Where the sea is, and where it goes: its edge as a part of the beach's height, from [none] (the sea gone above it, the sand alone)
/// through [rest] and [middle] to [full] (the sea all the way over it). Give it to one or more [SeaBeach]es; each moves the sea as told.
class SeaBeachController extends ChangeNotifier {
  SeaBeachController({this.rest = .30, double? edge}) : _target = edge ?? rest;

  /// No sea: its edge above the beach, past its longest wave's reach, so nothing of it shows.
  static const double none = -.5;

  /// The sea's edge in the middle of the beach.
  static const double middle = .5;

  /// The sea all the way over the beach, past its wavy edge.
  static const double full = 1.06;

  /// Where the sea's edge rests, as a part of the height.
  final double rest;

  double _target;
  Duration _duration = Duration.zero;
  Curve _curve = Curves.linear;
  bool _freshWave = false;

  /// Where the latest move set off from, and when: a beach that comes up during it picks it up where it has got to.
  double _from = 0;
  DateTime _startedAt = DateTime(0);

  /// Where the sea is along the latest move now.
  double get _now {
    if (_duration == Duration.zero) return _target;
    final t = DateTime.now().difference(_startedAt).inMicroseconds / _duration.inMicroseconds;
    return t >= 1 ? _target : _from + (_target - _from) * _curve.transform(t.clamp(0.0, 1.0));
  }

  Duration get _left {
    final left = _duration - DateTime.now().difference(_startedAt);
    return left.isNegative ? Duration.zero : left;
  }

  /// Where the sea is going, or is.
  double get edge => _target;

  /// Moves the sea's edge to [edge] over [duration]. [freshWave] sets the waves off on a new round with only the one coming in, for a
  /// sea rolling in over dry sand.
  void moveTo(double edge, {Duration duration = const Duration(milliseconds: 900), Curve curve = Curves.easeInOutCubic, bool freshWave = false}) {
    _from = _now;
    _startedAt = DateTime.now();
    _target = edge;
    _duration = duration;
    _curve = curve;
    _freshWave = freshWave;
    notifyListeners();
  }

  /// Puts the sea's edge at [edge] at once.
  void jumpTo(double edge, {bool freshWave = false}) => moveTo(edge, duration: Duration.zero, freshWave: freshWave);

  void toRest({Duration duration = const Duration(milliseconds: 900), Curve curve = Curves.easeInOutCubic, bool freshWave = false}) =>
      moveTo(rest, duration: duration, curve: curve, freshWave: freshWave);

  void toMiddle({Duration duration = const Duration(milliseconds: 900), Curve curve = Curves.easeInOutCubic, bool freshWave = false}) =>
      moveTo(middle, duration: duration, curve: curve, freshWave: freshWave);

  void toFull({Duration duration = const Duration(milliseconds: 900), Curve curve = Curves.easeInOutCubic}) => moveTo(full, duration: duration, curve: curve);

  void toNone({Duration duration = const Duration(milliseconds: 900), Curve curve = Curves.easeInOutCubic}) => moveTo(none, duration: duration, curve: curve);
}

/// The beach's colours: the sea from out deep to the shore, the sand, its grain and specks, the sand the waves have wet, and the foam.
@immutable
class SeaBeachPalette {
  const SeaBeachPalette({
    required this.deep,
    required this.mid,
    required this.shallow,
    required this.shore,
    required this.sandNear,
    required this.sandFar,
    required this.grain,
    required this.speck,
    required this.wet,
    required this.foam,
  });

  final Color deep, mid, shallow, shore, sandNear, sandFar, grain, speck, wet, foam;

  /// The open sea's colours, from out deep to the shore, at [seaStops].
  List<Color> get sea => [deep, mid, shallow, shore];

  static const seaStops = [0.0, .45, .8, 1.0];

  /// By day: lilac out deep, then pink, then peach at the shore, on golden sand.
  static const day = SeaBeachPalette(
    deep: Color(0xFFC39AE2),
    mid: Color(0xFFE596BC),
    shallow: Color(0xFFF2A9A2),
    shore: Color(0xFFF9D3BC),
    sandNear: Color(0xFFE3CA9C),
    sandFar: Color(0xFFF1E0BE),
    grain: Color(0x2E7A5C30),
    speck: Color(0xFF6B4F2A),
    wet: Color(0x73A98A5A),
    foam: Color(0xFFFFFFFF),
  );

  /// The same beach by moonlight.
  static const moonlight = SeaBeachPalette(
    deep: Color(0xFF26122E),
    mid: Color(0xFF552650),
    shallow: Color(0xFF752E4A),
    shore: Color(0xFF8E4464),
    sandNear: Color(0xFF2A2A30),
    sandFar: Color(0xFF3B3A3F),
    grain: Color(0x24FFFFFF),
    speck: Color(0xFF8D8C96),
    wet: Color(0x80101014),
    foam: Color(0xFFF0DCE0),
  );

  @override
  bool operator ==(Object other) =>
      other is SeaBeachPalette &&
      other.deep == deep &&
      other.mid == mid &&
      other.shallow == shallow &&
      other.shore == shore &&
      other.sandNear == sandNear &&
      other.sandFar == sandFar &&
      other.grain == grain &&
      other.speck == speck &&
      other.wet == wet &&
      other.foam == foam;

  @override
  int get hashCode => Object.hash(deep, mid, shallow, shore, sandNear, sandFar, grain, speck, wet, foam);
}

/// A beach seen from above, filling its place: the sea at the top, swells rolling in, waves washing up the sand one after another and
/// leaving it wet. [controller] moves the sea. With [meltInto], the sea's colours melt into it as the sea comes past its resting place
/// all the way over the beach, and its swells and foam calm. With the platform's reduced motion it stands still and the sea moves at once.
class SeaBeach extends StatefulWidget {
  const SeaBeach({super.key, required this.controller, this.palette = SeaBeachPalette.day, this.meltInto});

  final SeaBeachController controller;
  final SeaBeachPalette palette;
  final Color? meltInto;

  @override
  State<SeaBeach> createState() => _SeaBeachState();
}

class _SeaBeachState extends State<SeaBeach> with SingleTickerProviderStateMixin {
  /// Where the sea's edge is now, as a part of the height.
  late final _edge = AnimationController.unbounded(vsync: this, value: widget.controller._now);

  /// Following the one wave clock ([_Waves]).
  bool _following = false;

  @override
  void initState() {
    super.initState();
    _SandPainter.beaches++;
    // Told before it was up (the splash's sea, rolling in over dry sand from the start).
    if (widget.controller._freshWave) _Waves.instance.fresh();
    widget.controller.addListener(_move);
    // Up during a move: on with the rest of it.
    final left = widget.controller._left;
    if (left > Duration.zero) unawaited(_edge.animateTo(widget.controller.edge, duration: left));
  }

  @override
  void didUpdateWidget(SeaBeach old) {
    super.didUpdateWidget(old);
    if (old.controller == widget.controller) return;
    old.controller.removeListener(_move);
    widget.controller.addListener(_move);
    _edge.value = widget.controller.edge;
  }

  void _move() {
    final c = widget.controller;
    if (c._freshWave) _Waves.instance.fresh();
    if (c._duration == Duration.zero || _still) {
      _edge.value = c.edge;
    } else {
      unawaited(_edge.animateTo(c.edge, duration: c._duration, curve: c._curve));
    }
  }

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final moving = !_still;
    // Standing still, the waves never get round to coming back, so all of them stay.
    if (!moving) _Waves.instance.since = null;
    if (moving == _following) return;
    _following = moving;
    moving ? _Waves.instance.join() : _Waves.instance.leave();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_move);
    if (_following) _Waves.instance.leave();
    if (--_SandPainter.beaches == 0) _SandPainter.release();
    _edge.dispose();
    super.dispose();
  }

  /// The waves left out, a bit each: when the sea comes in over dry sand only the one coming in is there, and the others, which had
  /// already turned, wait out of sight until their next round, so no wet mark or foam comes in ahead of the water.
  int get _hidden {
    final since = _Waves.instance.since;
    if (since == null) return 0;
    var hidden = 0;
    for (var i = 0; i < _reach.length; i++) {
      final start = (_freshFlow + i / _reach.length) % 1;
      if (start >= _SeaPainter._turn && since < 1 - start) hidden |= 1 << i;
    }
    return hidden;
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The sand never changes, so it is drawn once into an image and that is painted.
          RepaintBoundary(
            child: CustomPaint(painter: _SandPainter(widget.palette, MediaQuery.devicePixelRatioOf(context))),
          ),
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_edge, _Waves.instance]),
              builder: (context, _) => CustomPaint(
                painter: _SeaPainter(
                  edge: _edge.value,
                  rest: widget.controller.rest,
                  flow: _Waves.instance.flow,
                  colors: widget.palette,
                  meltInto: widget.meltInto,
                  hidden: _hidden,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Where the waves start their round when the sea comes in over dry sand: one just setting out from the sea's edge, the other two past their turn.
const _freshFlow = .1;

/// The one wave clock every [SeaBeach] follows: wherever the beach shows, and when two show at once, it is the same sea at the same
/// moment, and only one clock ticks. It ticks while any beach is up.
class _Waves extends ChangeNotifier {
  _Waves._();

  static final instance = _Waves._();

  /// One round of all three waves, so one comes in every 5 s.
  static const _round = Duration(seconds: 15);

  late final _ticker = Ticker(_tick, debugLabel: 'sea beach waves');
  Duration _last = Duration.zero;
  int _followers = 0;

  /// The waves' motion, 0 to 1 and round again.
  double flow = 0;

  /// How far the waves have gone round since a fresh round began, until all of them have started a new one; null the rest of the time.
  double? since;

  void _tick(Duration elapsed) {
    final step = (elapsed - _last).inMicroseconds / _round.inMicroseconds;
    _last = elapsed;
    flow = (flow + step) % 1;
    final went = since;
    if (went != null) since = went + step < 1 ? went + step : null;
    notifyListeners();
  }

  /// The waves set off on a new round with only the one coming in shown. Asked for while beaches are being built (one mounting, one
  /// shown again), so it tells none of them: the next tick does, a frame later.
  void fresh() {
    flow = _freshFlow;
    since = 0;
  }

  void join() {
    if (_followers++ > 0) return;
    _last = Duration.zero;
    unawaited(_ticker.start());
  }

  void leave() {
    if (--_followers == 0) _ticker.stop();
  }
}

/// How far down the beach each wave reaches past the sea's edge with the sea at 30%, as parts of the height; less as the sea comes further down.
const _reach = [.22, .16, .26];
const double _reachAtEdge = .30;

/// The dry sand, with its grain.
class _SandPainter extends CustomPainter {
  const _SandPainter(this.colors, this.ratio);

  final SeaBeachPalette colors;
  final double ratio;

  /// The beaches up, so the image is let go of once the last has gone.
  static int beaches = 0;

  /// The one image, for the beach's size and colours: a whole screen of pixels. A frame already drawn keeps its own reference.
  static ui.Image? _sand;
  static (Size, SeaBeachPalette, double)? _sandKey;

  static void release() {
    _sand?.dispose();
    _sand = null;
    _sandKey = null;
  }

  ui.Image _image(Size size) {
    final key = (size, colors, ratio);
    final hit = _sand;
    if (hit != null && key == _sandKey) return hit;
    release();
    final recorder = ui.PictureRecorder();
    _draw(Canvas(recorder)..scale(ratio), size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync((size.width * ratio).ceil(), (size.height * ratio).ceil());
    picture.dispose();
    _sandKey = key;
    return _sand = image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final image = _image(size);
    canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), Rect.fromLTWH(0, 0, image.width / ratio, image.height / ratio), Paint());
  }

  void _draw(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.sandNear, colors.sandNear, colors.sandFar],
          stops: const [0, .45, 1],
        ).createShader(area),
    );
    final r = math.Random(7);
    canvas.drawPoints(
      PointMode.points,
      [for (var i = 0; i < 2600; i++) Offset(r.nextDouble() * size.width, r.nextDouble() * size.height)],
      Paint()
        ..color = colors.grain
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
    );
    // Little dots scattered over it, thicker down the beach: dark specks of shell and bright glints.
    final speck = Paint();
    for (var i = 0; i < 420; i++) {
      final at = Offset(r.nextDouble() * size.width, size.height * math.pow(r.nextDouble(), .6));
      final bright = i % 3 == 0;
      speck.color = (bright ? colors.foam : colors.speck).withValues(alpha: .3 + r.nextDouble() * .5);
      canvas.drawCircle(at, .7 + r.nextDouble() * r.nextDouble() * 1.5, speck);
    }
  }

  @override
  bool shouldRepaint(_SandPainter old) => old.colors != colors || old.ratio != ratio;
}

/// The froth behind a wave's edge: across the beach (0 to 1), how far back from the edge, and how big.
final List<(double, double, double)> _froth = () {
  final r = math.Random(11);
  return [for (var i = 0; i < 70; i++) ((i + r.nextDouble()) / 70, 3 + r.nextDouble() * r.nextDouble() * 30, .8 + r.nextDouble() * 2.4)];
}();

/// One wave: its place in its round (0 to 1), its shape, and how far it reaches past the sea's edge.
typedef _Wave = ({double p, double seed, double reach});

class _SeaPainter extends CustomPainter {
  const _SeaPainter({required this.edge, required this.rest, required this.flow, required this.colors, this.meltInto, this.hidden = 0});

  /// Where the sea's edge is, as a part of the height ([SeaBeachController]).
  final double edge;

  /// Where it rests: past it towards [SeaBeachController.full] the sea melts into [meltInto] and calms.
  final double rest;

  /// The waves' motion, 0 to 1 and round again.
  final double flow;
  final SeaBeachPalette colors;
  final Color? meltInto;

  /// The waves not drawn, a bit each.
  final int hidden;

  /// A wave's share of its round spent coming in, from out at sea to the top of the sand; the rest, about 9 s, it slides back.
  static const _turn = .38;

  /// How far out at sea a wave starts to build, under the surface of the picture until its crest forms.
  static const _out = 110.0;

  static final _comeIn = const Cubic(.35, 0, .25, 1);

  /// How far along its way a wave at [p] of its round is, 0 out at sea to 1 at the top of the sand: gathering speed, then slowing to a
  /// stop as the sand takes it; drawing back slowly at first.
  static double _run(double p) => p < _turn ? _comeIn.transform(p / _turn) : 1 - Curves.easeInOutSine.transform((p - _turn) / (1 - _turn));

  static double _smooth(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  /// [w] at [x]: a wave never lands all at once, some stretches run ahead of others. Can fall outside 0 to 1 at the ends of its round.
  double _at(double x, _Wave w) => w.p + .03 * math.sin(x / 130 + w.seed) + .015 * math.sin(x / 57 + w.seed * 1.7);

  /// The front of [w] at [x]; [held] keeps it at the top of the sand once it has turned back, where it leaves its mark.
  double _front(double x, double edge, _Wave w, {bool held = false}) {
    final at = _at(x, w);
    // A stretch running behind at the start of a round is still out at sea, not at the top of the sand from the round before.
    final run = held ? (at < 0 ? 0.0 : (at >= _turn ? 1.0 : _run(at))) : _run(at % 1);
    // Its outline changes only as it travels: stopped at the top of the sand it stays still, and so do its foam and wet mark.
    final seed = w.seed + run * 1.2;
    return edge - _out + (_out + w.reach) * run + math.sin(x / 70 + seed) * 9 + math.sin(x / 29 + seed * 2.3) * 4 + math.sin(x / 13 + seed * 3.1) * 1.4;
  }

  /// The open sea's surface: no line on it is straight, and it shifts slowly. Whole turns of [flow], so the loop has no seam.
  double _edge(double x, double base, double seed) {
    final turn = 2 * math.pi * flow;
    return base + math.sin(x / 70 + seed + turn) * 9 + math.sin(x / 29 + seed * 2.3 - turn) * 4 + math.sin(x / 13 + seed * 3.1 + turn * 2) * 1.4;
  }

  /// Everything above the line [y].
  Path _water(Size size, double Function(double x) y) {
    final path = Path()..moveTo(0, -40);
    for (var x = 0.0; x <= size.width + 6; x += 6) {
      path.lineTo(x, y(x));
    }
    return path
      ..lineTo(size.width + 6, -40)
      ..close();
  }

  Path _line(Size size, double Function(double x) y) {
    final path = Path()..moveTo(0, y(0));
    for (var x = 6.0; x <= size.width + 6; x += 6) {
      path.lineTo(x, y(x));
    }
    return path;
  }

  void _stroke(Canvas canvas, Path path, double width, double alpha) {
    if (alpha <= .005) return;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = colors.foam.withValues(alpha: alpha),
    );
  }

  /// Foam along the line [y], with the froth behind it.
  void _foam(Canvas canvas, Size size, double Function(double x) y, double strength) {
    if (strength <= .005) return;
    final dot = Paint()..color = colors.foam.withValues(alpha: .7 * strength);
    for (final (x, back, r) in _froth) {
      final at = x * size.width;
      canvas.drawCircle(Offset(at, y(at) - back), r * (.5 + .5 * strength), dot);
    }
    final line = _line(size, y);
    _stroke(canvas, line, 12 * strength, .28 * strength);
    _stroke(canvas, line, 1 + 2.2 * strength, .92 * strength);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    // Past its resting place towards all the way over the beach: the sea melts into the page and calms.
    final surge = ((edge - rest) / (SeaBeachController.full - rest)).clamp(0.0, 1.0);
    final calm = meltInto == null ? 1.0 : 1 - surge;
    Color melted(Color c) => meltInto == null ? c : Color.lerp(c, meltInto, surge)!;
    final shore = melted(colors.shore);
    final edgeY = h * edge;
    // The waves keep to the sand left below the sea; above its resting place they reach as far as there.
    final sand = (1 - math.max(edge, rest)).clamp(0.0, 1.0) / (1 - _reachAtEdge);
    final waves = <_Wave>[
      for (var i = 0; i < _reach.length; i++)
        if ((hidden & (1 << i)) == 0) (seed: i * 2.4 + .6, p: (flow + i / _reach.length) % 1, reach: _reach[i] * h * sand),
    ]..sort((a, b) => b.p.compareTo(a.p)); // The one drawing back goes under the one coming in.

    // How far each has drawn back, 0 until it turns.
    double back(_Wave w) => w.p < _turn ? 0 : (w.p - _turn) / (1 - _turn);

    // The sand the waves have wet, darkest just after they turn back, drying as they go.
    for (final w in waves) {
      canvas.drawPath(
        _water(size, (x) => _front(x, edgeY, w, held: true) + 6),
        Paint()..color = colors.wet.withValues(alpha: colors.wet.a * (1 - back(w))),
      );
    }

    // The waves: a thin sheet of clear water over the sand, under the open sea, which ends in the same colour, so no seam shows; thinnest
    // at its front, with the sand showing through.
    for (final w in waves) {
      final past = (_out + w.reach) * _run(w.p) - _out;
      if (past < -40) continue;
      canvas.drawPath(
        _water(size, (x) => _front(x, edgeY, w)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [shore, shore.withValues(alpha: .5)],
          ).createShader(Rect.fromLTRB(0, edgeY, size.width, edgeY + math.max(past, 1) + 24)),
      );
    }

    // The open sea: deep out at the top, turning lighter towards the shore.
    final sea = Rect.fromLTRB(0, 0, size.width, math.max(edgeY + 14, 1));
    canvas.drawPath(
      _water(size, (x) => _edge(x, edgeY, 0)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [melted(colors.deep), melted(colors.mid), melted(colors.shallow), shore],
          stops: SeaBeachPalette.seaStops,
        ).createShader(sea),
    );

    // Swells rolling in towards the shore.
    for (var i = 0; i < 3; i++) {
      final t = (flow * 3 + i / 3) % 1;
      _stroke(canvas, _line(size, (x) => _edge(x, edgeY * t, i * 1.9)), 1 + 2 * t, .26 * math.sin(math.pi * t) * calm);
    }

    for (final w in waves) {
      final drawn = back(w);
      if (w.p < _turn) {
        // Coming in: the crest forms out at sea, its foam gathering as it nears the shore. Held, so the stretches that arrive first wait there.
        _foam(canvas, size, (x) => _front(x, edgeY, w, held: true), _smooth(_run(w.p) / .4) * calm);
      } else {
        // Drawing back: the foam stays where the wave reached and fades into the sand; the water leaves with only a thin edge.
        _foam(canvas, size, (x) => _front(x, edgeY, w, held: true), (1 - drawn) * (1 - drawn) * calm);
        _stroke(canvas, _line(size, (x) => _front(x, edgeY, w)), 1.4, .4 * _smooth(drawn / .12) * (1 - drawn) * calm);
      }
    }
  }

  @override
  bool shouldRepaint(_SeaPainter old) =>
      old.edge != edge || old.rest != rest || old.flow != flow || old.colors != colors || old.meltInto != meltInto || old.hidden != hidden;
}
