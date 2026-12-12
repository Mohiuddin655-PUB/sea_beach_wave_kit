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
    required this.crab,
    required this.crabDark,
  });

  final Color deep, mid, shallow, shore, sandNear, sandFar, grain, speck, wet, foam;

  /// The little crabs on the sand: their shells, and their legs, claws and eyes.
  final Color crab, crabDark;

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
    crab: Color(0xFFF2762E),
    crabDark: Color(0xFFC4521C),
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
    crab: Color(0xFFC8643C),
    crabDark: Color(0xFF8E3F22),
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
      other.foam == foam &&
      other.crab == crab &&
      other.crabDark == crabDark;

  @override
  int get hashCode => Object.hash(deep, mid, shallow, shore, sandNear, sandFar, grain, speck, wet, foam, crab, crabDark);
}

/// A beach seen from above, filling its place: the sea at the top, swells rolling in, waves washing up the sand one after another and
/// leaving it wet, and now and then a little crab coming out of the sand for a walk. [controller] moves the sea. With [meltInto], the sea's colours melt into it as the sea comes past its resting place
/// all the way over the beach, and its swells and foam calm. With the platform's reduced motion it stands still and the sea moves at once.
class SeaBeach extends StatefulWidget {
  const SeaBeach({super.key, required this.controller, this.palette = SeaBeachPalette.day, this.meltInto, this.crabsClearOf = 0, this.waveFrom = 110});

  final SeaBeachController controller;
  final SeaBeachPalette palette;
  final Color? meltInto;

  /// How far up from the bottom no crab comes, in pixels: the height of what sits over the beach there, such as buttons.
  final double crabsClearOf;

  /// How far out at sea a wave starts to build, in pixels above the sea's edge, under the surface of the picture until its crest forms.
  final double waveFrom;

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
    final still = _still;
    // Standing still, the waves never get round to coming back, so all of them stay.
    if (still) _Waves.instance.since = null;
    // Unseen (a page over this one, a hidden tab), it stops following the clock, which is a plain ticker and wouldn't stop itself.
    final moving = !still && TickerMode.valuesOf(context).enabled;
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
          RepaintBoundary(child: CustomPaint(painter: _SandPainter(widget.palette, MediaQuery.devicePixelRatioOf(context)))),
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
                  crabs: _still ? const [] : _Waves.instance.crabs,
                  time: _Waves.instance.time,
                  crabsClearOf: widget.crabsClearOf,
                  out: widget.waveFrom,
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

  /// Seconds the clock has ticked, for the crabs.
  double time = 0;

  /// The crabs out on the sand, on every beach alike; never more than two.
  final crabs = <_Crab>[];

  final _random = math.Random();
  late double _nextCrab = _soon;

  double get _soon => time + 3 + _random.nextDouble() * 4;

  void _tick(Duration elapsed) {
    final dt = elapsed - _last;
    final step = dt.inMicroseconds / _round.inMicroseconds;
    _last = elapsed;
    flow = (flow + step) % 1;
    final went = since;
    if (went != null) since = went + step < 1 ? went + step : null;
    time += dt.inMicroseconds / Duration.microsecondsPerSecond;
    crabs.removeWhere((c) => time - c.born > c.life);
    if (time >= _nextCrab) {
      if (crabs.length < 2) crabs.add(_Crab.at(time, _random));
      _nextCrab = time + 6 + _random.nextDouble() * 8;
    }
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
    if (--_followers > 0) return;
    _ticker.stop();
    // Back on a beach later, no crab is caught halfway out.
    crabs.clear();
    _nextCrab = _soon;
  }
}

/// A little crab: it digs up out of its hole in the dry sand and wanders about, a few short ways each off at its own angle and a
/// little curved, turning between them, once stopping to wave its claws; then it digs itself a fresh hole where it has got to.
/// Each hole fills in after it. Where it comes up, as parts of the dry sand.
class _Crab {
  _Crab._(this.born, this.x, this.y, this.ways, this.waveAt);

  factory _Crab.at(double born, math.Random r) {
    var side = r.nextBool() ? 1.0 : -1.0;
    final ways = <_Way>[];
    for (var i = 3 + r.nextInt(3); i > 0; i--) {
      // Mostly on along the way it was going; now and then it turns back.
      if (ways.isNotEmpty && r.nextDouble() < .3) side = -side;
      ways.add(_Way.random(r, side));
    }
    return _Crab._(born, .08 + r.nextDouble() * .84, r.nextDouble(), ways, r.nextInt(ways.length - 1));
  }

  final double born, x, y;
  final List<_Way> ways;

  /// The stop after this way is the long one, where it waves its claws.
  final int waveAt;

  /// Digging out, and digging back down.
  static const emerge = .8;

  /// The hole filling in once it has gone.
  static const fill = .5;

  /// The stop where it waves its claws.
  static const wave = 1.1;

  /// The stop after way [i]: none after the last, where it digs in.
  double stopAfter(int i) => i == ways.length - 1 ? 0 : (i == waveAt ? wave : ways[i].stop);

  /// When it starts digging down.
  late final double digAt = emerge + [for (var i = 0; i < ways.length; i++) ways[i].walk + stopAfter(i)].reduce((x, y) => x + y);

  double get life => digAt + emerge + fill;
}

/// One way of a crab's wander: off at [angle] for [length] pixels, curved by [bend], in [bursts] dashes, then a [stop] to look about.
class _Way {
  const _Way(this.angle, this.length, this.bend, this.walk, this.bursts, this.stop);

  /// Towards the right for a [side] of 1, the left for -1, never steeply up or down the beach: crabs go sideways.
  factory _Way.random(math.Random r, double side) {
    final length = 24 + r.nextDouble() * 36;
    return _Way(
      (r.nextDouble() * 2 - 1) * .5 + (side < 0 ? math.pi : 0),
      length,
      (r.nextDouble() * 2 - 1) * .25,
      length / (40 + r.nextDouble() * 25),
      1 + r.nextInt(2),
      .2 + r.nextDouble() * .5,
    );
  }

  final double angle, length, bend, walk, stop;
  final int bursts;
}

/// Where a crab is and what it is doing at a moment: [turn] its body's angle; [heading] 1 going towards its right side, -1 its
/// left; [cycle] and [pace] its legs' step and how hard they work; [lean] into its way; [sink] down a hole, 1 out of sight;
/// [open] its claws waving.
typedef _Pose = ({Offset at, double turn, double heading, double cycle, double pace, double lean, double sink, double open});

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
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(0, 0, image.width / ratio, image.height / ratio),
      Paint(),
    );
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

/// A foam bubble behind a wave's edge: across the beach (0 to 1), how far back from the edge, its [size] (0 to 2 a dot, 3 a ring of
/// [r]), and its [life]: as the foam thins, the lowest go first, so the small ones burst before the big.
typedef _Bubble = ({double x, double back, int size, double r, double life});

/// The dots' radii and brightness, by size: the small ones packed and bright, the big ones softer.
const _bubbleRadius = [.8, 1.4, 2.2];
const _bubbleAlpha = [.9, .75, .6];

/// Each wave's own bubbles, so no two waves leave the same lace: most close to the edge, fewer further back.
final List<List<_Bubble>> _bubbles = [for (var w = 0; w < _reach.length; w++) _lace(math.Random(11 + w * 31))];

List<_Bubble> _lace(math.Random r) => [
  for (var i = 0; i < 440; i++)
    () {
      final roll = r.nextDouble();
      final size = roll < .5 ? 0 : (roll < .8 ? 1 : (roll < .93 ? 2 : 3));
      return (
        x: r.nextDouble(),
        back: 1 + math.pow(r.nextDouble(), 1.8).toDouble() * (size == 3 ? 36 : 50),
        size: size,
        r: 2.6 + r.nextDouble() * 3.4,
        life: .65 * r.nextDouble() + .35 * size / 3,
      );
    }(),
];

/// One wave: its place in its round (0 to 1), its shape, how far it reaches past the sea's edge, and which it is, for its bubbles.
typedef _Wave = ({double p, double seed, double reach, int i});

/// The waves at [flow] of their round, but the [hidden] ones, each reaching its share of [sand] pixels of sand.
List<_Wave> _waves(double flow, double sand, [int hidden = 0]) => [
  for (var i = 0; i < _reach.length; i++)
    if ((hidden & (1 << i)) == 0) (seed: i * 2.4 + .6, p: (flow + i / _reach.length) % 1, reach: _reach[i] * sand, i: i),
];

/// Where the waves coming in are now, for something afloat on the sea to ride them.
abstract final class SeaBeachWaves {
  /// The fronts of the waves coming in at [x], in pixels down a [SeaBeach] of [height] with its sea resting at [rest] and its waves
  /// from [waveFrom] ([SeaBeach.waveFrom]). The ones drawing back are left out: they no longer carry anything.
  static Iterable<double> frontsAt(double x, {required double height, required double rest, double waveFrom = 110}) sync* {
    final sea = _SeaPainter(edge: rest, rest: rest, flow: _Waves.instance.flow, colors: SeaBeachPalette.day, out: waveFrom);
    for (final w in _waves(sea.flow, height * (1 - rest).clamp(0.0, 1.0) / (1 - _reachAtEdge))) {
      if (w.p < _SeaPainter._turn) yield sea._front(x, height * rest, w);
    }
  }
}

class _SeaPainter extends CustomPainter {
  const _SeaPainter({
    required this.edge,
    required this.rest,
    required this.flow,
    required this.colors,
    this.meltInto,
    this.hidden = 0,
    this.crabs = const [],
    this.time = 0,
    this.crabsClearOf = 0,
    this.out = 110,
  });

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

  final List<_Crab> crabs;

  /// The wave clock's seconds, where the crabs are along their walks.
  final double time;

  /// [SeaBeach.crabsClearOf].
  final double crabsClearOf;

  /// A crab's shell width.
  static const _crabSize = 18.0;

  /// How far a crab's body goes in one full cycle of its legs: its feet stay put on the sand instead of sliding.
  static const _stride = _crabSize * .26;

  /// A wave's share of its round spent coming in, from out at sea to the top of the sand; the rest, about 9 s, it slides back.
  static const _turn = .38;

  /// [SeaBeach.waveFrom].
  final double out;

  /// How far apart, in pixels, the points along a wavy line are. They are joined by curves, so no corners show; closer points made
  /// the phone's renderer draw the edges in little steps.
  static const _dx = 8.0;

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
    return edge - out + (out + w.reach) * run + math.sin(x / 70 + seed) * 9 + math.sin(x / 29 + seed * 2.3) * 4 + math.sin(x / 13 + seed * 3.1) * 1.4;
  }

  /// The open sea's surface: no line on it is straight, and it shifts slowly. Whole turns of [flow], so the loop has no seam.
  double _edge(double x, double base, double seed) {
    final turn = 2 * math.pi * flow;
    return base + math.sin(x / 70 + seed + turn) * 9 + math.sin(x / 29 + seed * 2.3 - turn) * 4 + math.sin(x / 13 + seed * 3.1 + turn * 2) * 1.4;
  }

  /// Where the points along a wavy line are, across the screen and a little past its end.
  static List<double> _xs(Size size) => [for (var x = 0.0; x < size.width + 6 + _dx; x += _dx) x];

  /// The line [y] and everything to [beyond] of it: above it at -40, below it at the screen's height and 40 more.
  Path _side(Size size, double Function(double x) y, double beyond) {
    final xs = _xs(size);
    return Path()
      ..moveTo(0, beyond)
      ..addSmooth([for (final x in xs) Offset(x, y(x))])
      ..lineTo(xs.last, beyond)
      ..close();
  }

  /// Everything above the line [y].
  Path _water(Size size, double Function(double x) y) => _side(size, y, -40);

  /// Everything below the line [y].
  Path _below(Size size, double Function(double x) y) => _side(size, y, size.height + 40);

  Path _line(Size size, double Function(double x) y) {
    final points = [for (final x in _xs(size)) Offset(x, y(x))];
    return Path()
      ..moveTo(points.first.dx, points.first.dy)
      ..addSmooth(points);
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

  /// How thick [w]'s foam is at [x], 0 to 1: it gathers in clumps with thin stretches between.
  static double _clump(double x, _Wave w) =>
      (.5 + .35 * math.sin(x / 37 + w.seed * 2) + .25 * math.sin(x / 89 + w.seed * .7) + .15 * math.sin(x / 17 + w.seed * 4.1)).clamp(0.0, 1.0);

  /// [w]'s foam along the line [y], [drift] pixels back towards the sea: a band of froth, thicker in clumps, with lace of bubbles behind
  /// it and a bright edge. As [strength] falls it breaks up, the thin stretches and the small bubbles going first.
  void _foam(Canvas canvas, Size size, double Function(double x) y, double strength, _Wave w, {double drift = 0}) {
    if (strength <= .005) return;
    double at(double x) => y(x) - drift;
    _stroke(canvas, _line(size, at), 16 * strength, .2 * strength);

    // Back along the same points it went out on, so its ends are square, not cut on a slant.
    final xs = _xs(size);
    final band = Path()
      ..moveTo(0, at(0))
      ..addSmooth([for (final x in xs) Offset(x, at(x))])
      ..addSmooth([for (final x in xs.reversed) Offset(x, at(x) - (5 + 22 * _clump(x, w)) * strength)]);
    canvas.drawPath(band..close(), Paint()..color = colors.foam.withValues(alpha: .6 * strength));

    final dots = [<Offset>[], <Offset>[], <Offset>[]];
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9
      ..color = colors.foam.withValues(alpha: .6 * strength);
    for (final b in _bubbles[w.i]) {
      final x = b.x * size.width, clump = _clump(x, w);
      if (b.life > strength * (.3 + .7 * clump)) continue;
      // The lace stretches further back behind a clump.
      final spot = Offset(x, at(x) - b.back * (.6 + .4 * clump));
      b.size == 3 ? canvas.drawCircle(spot, b.r, ring) : dots[b.size].add(spot);
    }
    for (var s = 0; s < dots.length; s++) {
      if (dots[s].isEmpty) continue;
      canvas.drawPoints(
        PointMode.points,
        dots[s],
        Paint()
          ..color = colors.foam.withValues(alpha: _bubbleAlpha[s] * (.5 + .5 * strength))
          ..strokeWidth = _bubbleRadius[s] * 2
          ..strokeCap = StrokeCap.round,
      );
    }

    // The bright edge, broken where the foam is thin, more so as it fades.
    final edge = Path();
    var piece = <Offset>[];
    void endPiece() {
      if (piece.length > 1) {
        edge
          ..moveTo(piece.first.dx, piece.first.dy)
          ..addSmooth(piece);
      }
      piece = [];
    }

    for (final x in _xs(size)) {
      _clump(x, w) < .2 + .6 * (1 - strength) ? endPiece() : piece.add(Offset(x, at(x)));
    }
    endPiece();
    _stroke(canvas, edge, 1.4 + 2.4 * strength, .95 * strength);
  }

  /// Each crab where it has got to, on the dry sand below the longest wave's reach with the sea resting, so no wave washes over one;
  /// the sea coming further down covers them, drawn over them.
  void _crabs(Canvas canvas, Size size) {
    if (crabs.isEmpty) return;
    final h = size.height;
    final top = h * rest + _reach.reduce(math.max) * h * (1 - rest) / (1 - _reachAtEdge) + 30;
    // Clear of what sits at the bottom: a crab's claws and feet reach most of its size below its hole.
    final bottom = h - math.max(30.0, crabsClearOf + _crabSize);
    if (bottom <= top) return;
    final area = Rect.fromLTRB(_crabSize, top, size.width - _crabSize, bottom);
    for (final c in crabs) {
      _crab(canvas, c, _route(c, Offset(c.x * size.width, top + c.y * (bottom - top)), area), time - c.born);
    }
  }

  /// A crab's wander on this beach, from [start]: each way's start, curve point and end. A way that would leave [area] turns back.
  static List<(Offset, Offset, Offset)> _route(_Crab c, Offset start, Rect area) {
    final route = <(Offset, Offset, Offset)>[];
    var from = start;
    for (final way in c.ways) {
      var by = Offset(math.cos(way.angle), math.sin(way.angle)) * way.length;
      final ahead = from + by;
      if (ahead.dx < area.left || ahead.dx > area.right) by = Offset(-by.dx, by.dy);
      if (ahead.dy < area.top || ahead.dy > area.bottom) by = Offset(by.dx, -by.dy);
      final to = Offset((from + by).dx.clamp(area.left, area.right), (from + by).dy.clamp(area.top, area.bottom));
      route.add((from, Offset.lerp(from, to, .5)! + Offset(-(to - from).dy, (to - from).dx) * way.bend, to));
      from = to;
    }
    return route;
  }

  static Offset _along((Offset, Offset, Offset) way, double t) {
    final (from, curve, to) = way;
    return from * ((1 - t) * (1 - t)) + curve * (2 * (1 - t) * t) + to * (t * t);
  }

  /// The body's angle and which side leads for going along [way] at [t]: a crab keeps its side to where it's going.
  static (double, double) _facing((Offset, Offset, Offset) way, double t) {
    final (from, curve, to) = way;
    final d = (curve - from) * (1 - t) + (to - curve) * t;
    final angle = math.atan2(d.dy, d.dx);
    return d.dx >= 0 ? (angle, 1.0) : (angle + (angle > 0 ? -math.pi : math.pi), -1.0);
  }

  /// Where [c] is at [a] seconds on [route].
  _Pose _pose(_Crab c, List<(Offset, Offset, Offset)> route, double a) {
    const e = _Crab.emerge;
    if (a < e) {
      final (turn, heading) = _facing(route.first, 0);
      return (at: route.first.$1, turn: turn, heading: heading, cycle: a * 7, pace: 1, lean: 0, sink: 1 - Curves.easeOutCubic.transform(a / e), open: 0);
    }
    var t = a - e, covered = 0.0;
    for (var i = 0; i < route.length; i++) {
      final way = c.ways[i], length = (route[i].$3 - route[i].$1).distance;
      if (t < way.walk) {
        final (along, speed) = _scuttle(t / way.walk, way.bursts);
        final (turn, heading) = _facing(route[i], along);
        return (
          at: _along(route[i], along),
          turn: turn,
          heading: heading,
          // The legs' cycle follows the ground covered, so a planted foot stays where it is.
          cycle: (covered + length * along) / _stride,
          pace: speed,
          lean: speed,
          sink: 0,
          open: 0,
        );
      }
      t -= way.walk;
      covered += length;
      final stop = c.stopAfter(i);
      if (t < stop) {
        // Stopped, it turns on the spot to its next way, its legs shuffling to turn it.
        final (from, wasHeading) = _facing(route[i], 1);
        final (to, heading) = _facing(route[i + 1], 0);
        final u = t / stop;
        final shuffle = math.sin(math.pi * u) * math.min(1.0, (to - from).abs() * 2 + (wasHeading != heading ? .3 : 0));
        return (
          at: route[i].$3,
          turn: from + (to - from) * Curves.easeInOut.transform(u),
          heading: u < .5 ? wasHeading : heading,
          cycle: a * 5,
          pace: .6 * shuffle,
          lean: 0,
          sink: 0,
          open: i == c.waveAt ? math.sin(math.pi * u) : 0,
        );
      }
      t -= stop;
    }
    final (turn, heading) = _facing(route.last, 1);
    return (
      at: route.last.$3,
      turn: turn,
      heading: heading,
      cycle: a * 7,
      pace: t < e ? 1 : 0,
      lean: 0,
      sink: t < e ? Curves.easeInCubic.transform(t / e) : 1,
      open: 0,
    );
  }

  /// [t] of a walk made in [n] dashes, each easing off before the next: how far along it is, and how fast it's going, 0 to 1.
  static (double, double) _scuttle(double t, int n) {
    const moving = .78;
    final at = math.min(t * n, n - 1e-6);
    final dash = at.floor();
    final local = math.min((at - dash) / moving, 1.0);
    return ((dash + Curves.easeInOut.transform(local)) / n, local < 1 ? math.sin(math.pi * local) : 0.0);
  }

  void _crab(Canvas canvas, _Crab c, List<(Offset, Offset, Offset)> route, double a) {
    const s = _crabSize, e = _Crab.emerge, f = _Crab.fill;
    final (:at, :turn, :heading, :cycle, :pace, :lean, :sink, :open) = _pose(c, route, a);
    final digging = sink > 0 && sink < 1;
    // The hole it came out of opens as it digs up and fills in once it has walked off; the new one opens as it digs down and
    // fills in after it.
    final left = e + c.ways.first.walk;
    final first = a < .3 ? a / .3 : (a < left ? 1.0 : 1 - (a - left) / f);
    final dig = c.digAt;
    final last = a < dig ? 0.0 : (a < dig + e ? math.min(1.0, (a - dig) / .3) : 1 - (a - dig - e) / f);
    final start = route.first.$1, end = route.last.$3;
    for (final (spot, opened) in [(start, first), (end, last)]) {
      if (opened > 0) _hole(canvas, spot, opened);
    }
    final opened = a < e ? first : last;
    if (digging) _flungSand(canvas, a < e ? start : end, a, 1 - (2 * sink - 1).abs());
    if (sink >= 1) return;
    // Each step lifts the body a little and rocks it; digging, it shuffles side to side as it works itself in or out.
    final shuffle = digging ? math.sin(a * 36) * s * .05 : 0.0;
    final down = Offset(shuffle, sink * s * .8);
    final body = down + Offset(0, -s * .04 * pace * (.5 - .5 * math.cos(4 * math.pi * cycle)));
    final rock = pace * (heading * .05 * lean + .04 * math.sin(2 * math.pi * cycle));
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    // In the hole, what has gone below the sand is hidden: only what is above the ground or inside the hole's mouth shows.
    if (sink > 0) {
      canvas.clipPath(
        Path()
          ..addRect(Rect.fromLTRB(-s * 4, -s * 4, s * 4, 0))
          ..addOval(Rect.fromCenter(center: Offset.zero, width: s * 1.05 * opened, height: s * .42 * opened)),
      );
    }
    canvas.rotate(turn);
    final upper = Paint()
      ..color = colors.crabDark
      ..strokeWidth = s * .085
      ..strokeCap = StrokeCap.round;
    final lower = Paint()
      ..color = colors.crabDark
      ..strokeWidth = s * .06
      ..strokeCap = StrokeCap.round;
    // Four jointed legs a side, in two sets that take turns, as a crab's do: one set planted and pushing while the other lifts and
    // reaches the way it's going. In the hole they fold in.
    for (final side in const [-1.0, 1.0]) {
      for (var i = 0; i < 4; i++) {
        final root = Offset(side * s * .3, (i - 1.5) * s * .12);
        final hip = body + root;
        final angle = (side > 0 ? 0 : math.pi) + side * ((i - 1.5) * .45 - .15);
        final phase = (cycle + (i + (side > 0 ? 1 : 0)) % 2 * .5) % 1;
        final planted = phase < .5;
        // Where the foot is in its step, in strides: back under the body while planted, forward again in the air.
        final step = pace > 0 ? (planted ? .25 - phase : phase - .75) : 0.0;
        final raise = pace > 0 && !planted ? math.sin(math.pi * (phase - .5) * 2) * math.min(1.0, pace * 3) : 0.0;
        final reach = s * .5 * (1 - .15 * raise) * (1 - .45 * sink);
        final foot = down + root + Offset(math.cos(angle), math.sin(angle)) * reach + Offset(heading * step * _stride, -raise * s * .1);
        // The knee stands up above the line from hip to foot, higher while the leg is in the air.
        final knee = Offset.lerp(hip, foot, .45)! + Offset(side * s * .03, -s * (.14 + .06 * raise));
        canvas
          ..drawLine(hip, knee, upper)
          ..drawLine(knee, foot, lower);
      }
    }
    // The shadow stays on the sand while the body bobs, and goes with it into the hole.
    canvas.drawOval(Rect.fromCenter(center: Offset(0, s * .08), width: s * .86 * (1 - sink), height: s * .62 * (1 - sink)), Paint()..color = colors.wet);
    canvas
      ..save()
      ..translate(body.dx, body.dy)
      ..rotate(rock);
    for (final side in const [-1.0, 1.0]) {
      // A claw held up in front, nodding with its steps; stopped, the two wave in turn, opening wide.
      final wave = open * (.6 + .4 * math.sin(a * 9 + (side > 0 ? math.pi : 0)));
      final nod = pace * s * .03 * math.sin(2 * math.pi * cycle + (side > 0 ? math.pi : 0));
      final claw = Offset(side * (s * .36 + wave * s * .12), s * .48 - wave * s * .14 + nod);
      final elbow = Offset(side * s * .4, s * .3 - wave * s * .08);
      canvas
        ..drawLine(Offset(side * s * .2, s * .2), elbow, upper)
        ..drawLine(elbow, claw, upper)
        ..drawCircle(claw, s * .15, Paint()..color = colors.crab)
        // The pincer's gap, wider as it opens.
        ..drawLine(claw, claw + Offset(side * s * .02, s * (.1 + .06 * wave)), lower..strokeWidth = s * (.03 + .03 * wave));
      lower.strokeWidth = s * .06;
    }
    canvas
      ..drawOval(Rect.fromCenter(center: Offset.zero, width: s * .8, height: s * .56), Paint()..color = colors.crab)
      ..drawOval(Rect.fromCenter(center: Offset(0, -s * .08), width: s * .46, height: s * .24), Paint()..color = colors.foam.withValues(alpha: .18));
    for (final side in const [-1.0, 1.0]) {
      final eye = Offset(side * s * .14, s * .26);
      canvas
        ..drawLine(Offset(side * s * .1, s * .18), eye, lower)
        ..drawCircle(eye, s * .075, Paint()..color = colors.foam)
        ..drawCircle(eye, s * .04, Paint()..color = colors.crabDark);
    }
    canvas
      ..restore()
      ..restore();
  }

  void _hole(Canvas canvas, Offset at, double open) => canvas.drawOval(
    Rect.fromCenter(center: at, width: _crabSize * 1.05 * open, height: _crabSize * .42 * open),
    Paint()..color = colors.speck.withValues(alpha: .55),
  );

  /// Grains thrown up out of the hole as a crab digs, [amount] 0 to 1: each flies out to a side in an arc and fades as it lands.
  void _flungSand(Canvas canvas, Offset hole, double a, double amount) {
    const s = _crabSize;
    final paint = Paint();
    for (var k = 0; k < 6; k++) {
      final side = k.isEven ? 1.0 : -1.0;
      final t = (a * 2.6 + k * .37) % 1;
      final spot = hole + Offset(side * (s * .3 + t * s * (.7 + k * .08)), -math.sin(math.pi * t) * s * (.45 + k % 3 * .12));
      canvas.drawCircle(spot, s * .045, paint..color = colors.speck.withValues(alpha: .8 * amount * (1 - t)));
    }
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
    final waves = _waves(flow, h * sand, hidden)..sort((a, b) => b.p.compareTo(a.p)); // The one drawing back goes under the one coming in.

    // How far each has drawn back, 0 until it turns.
    double back(_Wave w) => w.p < _turn ? 0 : (w.p - _turn) / (1 - _turn);

    // The sand the waves have wet, darkest just after they turn back, drying as they go.
    for (final w in waves) {
      canvas.drawPath(_water(size, (x) => _front(x, edgeY, w, held: true) + 6), Paint()..color = colors.wet.withValues(alpha: colors.wet.a * (1 - back(w))));
    }

    _crabs(canvas, size);

    // The open sea: deep out at the top, turning lighter towards the shore, and the shore's colour past it.
    final water = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [melted(colors.deep), melted(colors.mid), melted(colors.shallow), shore],
        stops: SeaBeachPalette.seaStops,
      ).createShader(Rect.fromLTRB(0, 0, size.width, math.max(edgeY + 14, 1)));

    // The waves: a sheet of water over the sand, under the open sea, in the sea's own paint, so where the sea's wavy edge crosses it
    // no seam shows. Solid: its front is under the foam.
    for (final w in waves) {
      if ((out + w.reach) * _run(w.p) - out < -40) continue;
      canvas.drawPath(_water(size, (x) => _front(x, edgeY, w)), water);
    }

    canvas.drawPath(_water(size, (x) => _edge(x, edgeY, 0)), water);

    // Swells rolling in towards the shore.
    for (var i = 0; i < 3; i++) {
      final t = (flow * 3 + i / 3) % 1;
      _stroke(canvas, _line(size, (x) => _edge(x, edgeY * t, i * 1.9)), 1 + 2 * t, .26 * math.sin(math.pi * t) * calm);
    }

    for (final w in waves) {
      final drawn = back(w);
      canvas.save();
      // Each wave that set off after it washes its foam away as far as it has come, for good: drawing back, it leaves none behind.
      for (final v in waves) {
        if (v.p < w.p) canvas.clipPath(_below(size, (x) => _front(x, edgeY, v, held: true)));
      }
      if (w.p < _turn) {
        // Coming in: the crest forms out at sea, its foam gathering as it nears the shore. Held, so the stretches that arrive first wait there.
        _foam(canvas, size, (x) => _front(x, edgeY, w, held: true), _smooth(_run(w.p) / .4) * calm, w);
      } else {
        // Drawing back: the foam stays near where the wave reached, slipping back a little with the water and breaking up into the
        // sand; the water leaves with only a thin edge.
        _foam(canvas, size, (x) => _front(x, edgeY, w, held: true), (1 - drawn) * (1 - drawn) * calm, w, drift: 12 * Curves.easeOut.transform(drawn));
        _stroke(canvas, _line(size, (x) => _front(x, edgeY, w)), 1.4, .4 * _smooth(drawn / .12) * (1 - drawn) * calm);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SeaPainter old) =>
      old.edge != edge ||
      old.rest != rest ||
      old.out != out ||
      old.flow != flow ||
      old.colors != colors ||
      old.meltInto != meltInto ||
      old.hidden != hidden ||
      old.time != time ||
      old.crabsClearOf != crabsClearOf;
}

extension on Path {
  /// On through [points] in a smooth curve: from each midpoint to the next, bending at the point between.
  void addSmooth(List<Offset> points) {
    lineTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length - 1; i++) {
      final mid = Offset.lerp(points[i], points[i + 1], .5)!;
      quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
    }
    lineTo(points.last.dx, points.last.dy);
  }
}
