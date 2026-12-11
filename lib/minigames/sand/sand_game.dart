import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart' show TextStyle, FontWeight, TextPainter, TextSpan, TextAlign;

import '../../balance/balance.dart';
import '../../garden/progress.dart';
import '../../i18n/i18n.dart';
import '../../ui/fx/sfx.dart';
import '../../ui/theme/palette.dart';
import '../common/screen_space.dart';
import '../common/grade.dart';
import '../stack/stack_rules.dart';
import '../stack/stone_painter.dart';
import '../common/minigame_screen.dart';
import 'sand_painter.dart';
import 'sand_shapes.dart';

enum _Phase { draw, rake, done }

/// Arenero: se recorre una figura guía sin levantar el dedo; después un
/// rastrillo pasa por el trazo del jugador (no por la guía) y deja surcos.
/// La figura sale al azar y cada vez distinta (tamaño, giro, rasgo), y a veces
/// hay una piedrita cerca del camino: el rastrillo la rodea, y rodearla limpio
/// suma un poco. El dibujo queda en el jardín hasta el próximo.
class SandGame extends FlameGame with ScreenSpace, DragCallbacks {
  final void Function(RunOutcome) finish;
  final BalanceSection b = Balance.instance.sand;

  SandGame(this.finish);

  late final SandShape shape;
  late final List<P> guide;
  late final SandScorer scorer;
  Pebble? pebble;
  bool _pebbleTouched = false, _pebbleNear = false;
  final _rng = Random();

  final strokes = <List<P>>[];
  P? _smoothed;
  _Phase _phase = _Phase.draw;
  double _t = 0;
  double _rakeT = 0;
  double _guideAlpha = 1;
  SandScore? _score;
  Picture? _sandTexture;
  Vector2? _textureSize;

  @override
  Color backgroundColor() => Palette.sand;

  @override
  Future<void> onLoad() async {
    final p = Progress.instance;
    final done = p.sandFigures;
    final learning = b.i('hardAfterFigures');
    shape = pickShape(_rng, done: done, last: p.sandLastShape, learning: learning);
    guide = shapePoints(shape, done == 0 ? plainVariant : randomVariant(_rng, b));
    final tol = done < learning ? b.d('toleranceEasy') : b.d('toleranceHard');
    scorer = SandScorer(b, guide, tol);
    if (done >= b.i('pebbleFrom')) pebble = placePebble(_rng, guide, tol, b);
  }

  /// Cuadro de dibujo en pantalla.
  Rect get box {
    final side = min(size.x * 0.9, size.y * 0.62);
    return Rect.fromCenter(center: Offset(size.x / 2, size.y * 0.48), width: side, height: side);
  }

  P _toBox(Vector2 v) => (x: (v.x - box.left) / box.width, y: (v.y - box.top) / box.height);

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_phase != _Phase.draw) return;
    Haptics.light();
    final p = _avoid(_toBox(event.canvasPosition));
    _smoothed = p;
    strokes.add([p]);
    SoundBoard.instance.loop(Ambience.rake, volume: 0.4, fade: const Duration(milliseconds: 150));
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (_phase != _Phase.draw || _smoothed == null) return;
    final raw = _toBox(event.canvasEndPosition);
    // Suavizado en tiempo real (asistencia invisible).
    final k = b.d('smoothing');
    final s = _avoid((x: _smoothed!.x * k + raw.x * (1 - k), y: _smoothed!.y * k + raw.y * (1 - k)));
    _smoothed = s;
    strokes.last.add(s);
  }

  /// Corre el trazo fuera de la piedrita y anota si se la rozó o se la rodeó.
  P _avoid(P p) {
    final s = pebble;
    if (s == null) return p;
    final d = sqrt(pow(p.x - s.at.x, 2) + pow(p.y - s.at.y, 2));
    if (d < s.r * b.d('pebbleNear')) _pebbleNear = true;
    if (d < s.r && !_pebbleTouched) {
      _pebbleTouched = true;
      Haptics.light();
      SoundBoard.instance.play(Sfx.stackPlace, volume: 0.2);
    }
    return deflect(p, s);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    SoundBoard.instance.stopLoop(Ambience.rake, fade: const Duration(milliseconds: 300));
    _smoothed = null;
    if (_phase == _Phase.draw && scorer.coverage(strokes) >= b.d('finishCoverage')) _startRake();
  }

  /// Se rodeó la piedra sin tocarla: suma, y el resultado lo cuenta.
  bool _clean = false;

  void _startRake() {
    _phase = _Phase.rake;
    final clean = pebble != null && _pebbleNear && !_pebbleTouched;
    _clean = clean;
    _score = scorer.score(strokes, bonus: clean ? b.d('pebbleBonus') : 0);
    // El dibujo quedó: un barrido suave y el rastrillo entra.
    SoundBoard.instance.play(Sfx.sweep, volume: 0.35);
    Haptics.medium();
    if (clean) SoundBoard.instance.play(Sfx.rainNote, variant: 4, volume: 0.3);
    // El rastrillo pasa por una versión más suave del trazo: el jugador ve su
    // dibujo, pero más prolijo (asistencia invisible).
    for (var i = 0; i < strokes.length; i++) {
      strokes[i] = chaikin(resample(strokes[i], 0.015), iterations: 3);
    }
    SoundBoard.instance.loop(Ambience.rake, volume: 0.3, fade: const Duration(milliseconds: 400));
  }

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    if (_phase == _Phase.draw && _t > b.d('timeLimit') && _smoothed == null) {
      if (strokes.isEmpty) strokes.add([]);
      _startRake();
    }
    if (_phase == _Phase.rake) {
      _guideAlpha = max(0, _guideAlpha - dt * 2);
      _rakeT += dt / b.d('rakeSeconds');
      if (_rakeT >= 1) {
        _rakeT = 1;
        _phase = _Phase.done;
        SoundBoard.instance.stopLoop(Ambience.rake);
        _end();
      }
    }
  }

  void _end() {
    final s = _score!;
    closeRun(world, Vector2(size.x / 2, box.top - 10), s.stars);
    final flat = [
      for (final st in strokes)
        for (final p in resample(st, 0.012)) ...[p.x, p.y],
    ];
    Progress.instance.setSandDrawing(flat, shape: shape);
    Future.delayed(const Duration(milliseconds: 1300), () {
      String pct(double v) => '${(v.clamp(0.0, 1.0) * 100).round()}%';
      finish(
        RunOutcome(
          score: (s.total * 1000).round(),
          stars: s.stars,
          headline: tr('sand.shape.${shape.name}'),
          // De dónde salió el puntaje, para saber qué mejorar.
          detail: [
            tr('sand.precision', {'v': pct(s.precision)}),
            tr('sand.coverage', {'v': pct(s.coverage)}),
            tr('sand.flow', {'v': pct((s.continuity + s.smoothness) / 2)}),
            if (_clean) tr('sand.clean'),
          ].join(' · '),
        ),
      );
    });
  }

  @override
  void render(Canvas canvas) {
    final rect = Rect.fromLTWH(0, 0, size.x, size.y);
    if (_sandTexture == null || _textureSize != size) {
      _textureSize = size.clone();
      _sandTexture = sandTexture(rect.size);
    }
    canvas.drawPicture(_sandTexture!);
    final r = box;
    final stone = pebble;
    if (stone != null) {
      final c = Offset(r.left + stone.at.x * r.width, r.top + stone.at.y * r.height);
      final px = stone.r * r.width * 2;
      canvas.drawOval(
        Rect.fromCenter(center: c + Offset(px * 0.08, px * 0.22), width: px * 1.1, height: px * 0.7),
        Paint()..color = Palette.sandShadow.withValues(alpha: 0.7),
      );
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(px / 0.36);
      paintStone(canvas, _pebbleLook);
      canvas.restore();
    }
    // Guía tenue.
    if (_guideAlpha > 0) {
      final path = pathOf(guide, r);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r.width * scorer.tolerance * 0.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Palette.sandLight.withValues(alpha: 0.55 * _guideAlpha),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Palette.ink.withValues(alpha: 0.25 * _guideAlpha),
      );
      if (strokes.isEmpty) {
        final s = guide.first;
        final pulse = 10 + 4 * sin(_t * 5);
        canvas.drawCircle(
          Offset(r.left + s.x * r.width, r.top + s.y * r.height),
          pulse,
          Paint()..color = Palette.moss.withValues(alpha: 0.8 * _guideAlpha),
        );
      }
    }
    if (_phase == _Phase.draw) {
      for (final st in strokes) {
        canvas.drawPath(
          pathOf(st, r),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = Palette.sandShadow.withValues(alpha: 0.6),
        );
      }
      _hint(canvas, tr('sand.hint'));
    } else {
      final head = drawGrooves(canvas, strokes, r, _rakeT);
      if (head != null && _phase == _Phase.rake) drawRake(canvas, head.$1, head.$2);
    }
    super.render(canvas);
  }

  late final _pebbleLook = StoneShape(StoneKind.pebble, 0.36, 0.28, _rng.nextInt(stoneTones), _rng.nextInt(1 << 20));

  void _hint(Canvas canvas, String s) {
    final tp = TextPainter(
      text: TextSpan(
        text: '${tr('sand.shape.${shape.name}')}\n$s',
        style: const TextStyle(color: Palette.ink, fontSize: 17, fontWeight: FontWeight.w500, height: 1.4),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.x - 48);
    tp.paint(canvas, Offset((size.x - tp.width) / 2, box.bottom + 24));
  }
}
