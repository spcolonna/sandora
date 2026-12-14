import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/particles.dart';
import 'package:flutter/animation.dart' show Cubic, Curves;
import 'package:flutter/painting.dart';

import '../../i18n/i18n.dart';
import '../../ui/fx/sfx.dart';
import '../../ui/theme/palette.dart';

/// Calidad de un acierto. Cada nivel tiene partículas, sonido y vibración
/// claramente distintos (GDD, pilar 5), pero ninguno explota: las partículas
/// son lucecitas que flotan y se apagan despacio (pilar 8).
enum Grade {
  good(6, 1, Palette.good),
  great(11, 2, Palette.great),
  perfect(18, 3, Palette.perfect);

  final int particles;
  final int points;
  final Color color;
  const Grade(this.particles, this.points, this.color);

  String get label => tr('grade.$name');
}

final _rng = Random();

/// Halo suave de una lucecita, ya desenfocado: un círculo de radio 2,2 con
/// desenfoque 1, en unidades del radio de la lucecita (cabe en ±[_glowSpan]).
const _glowUnit = 20.0, _glowSpan = 5.4;
const _glowSrc = Rect.fromLTWH(0, 0, 2 * _glowUnit * _glowSpan, 2 * _glowUnit * _glowSpan);
final _glows = <int, ui.Image>{};

ui.Image _glow(Color c) => _glows[c.toARGB32()] ??= () {
  final rec = ui.PictureRecorder();
  const mid = _glowUnit * _glowSpan;
  Canvas(rec).drawCircle(
    const Offset(mid, mid),
    _glowUnit * 2.2,
    Paint()
      ..color = c
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _glowUnit),
  );
  return rec.endRecording().toImageSync((2 * mid).round(), (2 * mid).round());
}();

/// Lo que tapan la isla, la barra de inicio y el botón de pausa: los avisos
/// flotantes no se meten ahí. Lo fija la pantalla del minijuego.
EdgeInsets feedbackInsets = EdgeInsets.zero;

/// Corre [center] lo justo para que una caja de [box] (centrada ahí, que
/// después sube [rise]) quede entera dentro de la pantalla del juego.
Vector2 keepOnScreen(Component parent, Vector2 center, Vector2 box, {double rise = 0, double margin = 12}) {
  final game = parent.findGame();
  if (game == null || !game.hasLayout) return center;
  final size = game.size;
  double fit(double v, double lo, double hi) => lo > hi ? (lo + hi) / 2 : v.clamp(lo, hi);
  // El botón de pausa ocupa la franja de arriba (44 pt más su margen).
  final top = feedbackInsets.top + 60;
  final bottom = feedbackInsets.bottom + margin;
  return Vector2(
    fit(center.x, feedbackInsets.left + margin + box.x / 2, size.x - feedbackInsets.right - margin - box.x / 2),
    fit(center.y, top + box.y / 2 + rise, size.y - bottom - box.y / 2),
  );
}

/// Festeja [grade] en [position] (coordenadas de [parent]). Con [sound] en
/// false solo hay partículas, texto y vibración: en la lluvia el sonido es la
/// nota de la vasija.
///
/// Con [streak] (aciertos seguidos) hay más lucecitas, un "×n" debajo y una
/// nota que sube con cada acierto de la racha ([streakNote] en false la calla,
/// si el juego ya tiene su melodía).
void celebrate(
  Component parent,
  Vector2 position,
  Grade grade, {
  bool sound = true,
  double scale = 1,
  int streak = 0,
  bool streakNote = true,
  bool label = true,
}) {
  final count = grade.particles + 2 * min(streak, 6).toInt();
  _ripple(parent, position, grade.color, scale * (1 + 0.15 * grade.index));
  parent.add(
    ParticleSystemComponent(
      position: position.clone(),
      particle: Particle.generate(
        count: count,
        lifespan: 1.0 + 0.3 * grade.index,
        generator: (i) {
          // Salen hacia los costados y hacia arriba, frenan y suben flotando.
          final angle = -pi / 2 + (_rng.nextDouble() - 0.5) * pi * 1.4;
          final speed = (25 + _rng.nextDouble() * 30 * (grade.index + 1)) * scale;
          return AcceleratedParticle(
            speed: Vector2(cos(angle), sin(angle)) * speed,
            acceleration: Vector2(0, -18 * scale),
            child: ComputedParticle(
              renderer: (canvas, p) {
                // Aparece y se apaga con curva suave, sin cortes.
                final a = sin(pi * pow(p.progress, 0.6));
                final r = (2 + 0.8 * grade.index) * scale;
                // El halo es un dibujo hecho una vez por color: desenfocar
                // cada lucecita en cada cuadro era lo más caro del festejo.
                canvas.drawImageRect(
                  _glow(grade.color),
                  _glowSrc,
                  Rect.fromCircle(center: Offset.zero, radius: r * _glowSpan),
                  Paint()..color = Color.fromRGBO(0, 0, 0, 0.18 * a),
                );
                canvas.drawCircle(Offset.zero, r, Paint()..color = grade.color.withValues(alpha: 0.85 * a));
              },
            ),
          );
        },
      ),
    ),
  );
  final text = TextComponent(
    text: grade.label,
    anchor: Anchor.center,
    position: position + Vector2(0, -24 * scale),
    textRenderer: TextPaint(
      style: TextStyle(
        fontSize: (16 + 5 * grade.index) * scale,
        fontWeight: FontWeight.w700,
        // Más oscuro que las lucecitas: el ámbar puro se perdía sobre la arena.
        color: grade == Grade.good ? Palette.mossDark : Color.lerp(grade.color, Palette.ink, 0.35),
        shadows: const [Shadow(color: Color(0xCCFFF8EA), blurRadius: 6)],
      ),
    ),
  );
  text.add(
    MoveByEffect(Vector2(0, -28 * scale), EffectController(duration: 1.2, curve: const Cubic(0.2, 0.8, 0.4, 1))),
  );
  text.add(
    OpacityEffect.fadeOut(
      EffectController(duration: 0.5, startDelay: 0.7, curve: Curves.easeIn),
      onComplete: text.removeFromParent,
    ),
  );
  text.position = keepOnScreen(parent, text.position, text.size, rise: 28 * scale);
  if (label) parent.add(text);
  if (streak >= 2) {
    _float(parent, '×$streak', position + Vector2(0, 2 * scale), 15 * scale, Palette.lantern, delay: 0.12);
    // Pentatónica que sube y vuelve a empezar: la racha se escucha.
    if (streakNote) SoundBoard.instance.play(Sfx.rainNote, variant: (streak - 2) % 5 + 1, volume: 0.32);
  }

  switch (grade) {
    case Grade.good:
      if (sound) SoundBoard.instance.play(Sfx.good, volume: 0.45);
      Haptics.light();
    case Grade.great:
      if (sound) SoundBoard.instance.play(Sfx.great, volume: 0.5);
      Haptics.medium();
    case Grade.perfect:
      if (sound) SoundBoard.instance.play(Sfx.perfect, volume: 0.55);
      Haptics.perfect();
  }
}

/// El cierre de una partida, antes del panel: campanitas que bajan, un
/// golpe suave y, si hubo estrellas, lucecitas en [position]. Así ningún
/// juego termina en silencio.
void closeRun(Component parent, Vector2 position, int stars) {
  SoundBoard.instance.play(Sfx.finish, volume: 0.5);
  Haptics.medium();
  if (stars > 0) celebrate(parent, position, Grade.values[stars - 1], sound: false, scale: 1.3);
}

/// Un error: un sonido de madera apagado y una vibración leve. Avisa sin retar.
void missCue({double volume = 0.35}) {
  SoundBoard.instance.play(Sfx.miss, volume: volume);
  Haptics.light();
}

/// Estrellas (0 a 3) según los umbrales crecientes [thresholds].
int starsFor(double value, List<double> thresholds) => thresholds.where((t) => value >= t).length;

/// Un anillo que se abre despacio donde se acertó.
void _ripple(Component parent, Vector2 position, Color color, double scale) {
  parent.add(
    ParticleSystemComponent(
      position: position.clone(),
      particle: ComputedParticle(
        lifespan: 0.9,
        renderer: (canvas, p) {
          final e = Curves.easeOutCubic.transform(p.progress);
          canvas.drawCircle(
            Offset.zero,
            (8 + 46 * e) * scale,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3 * (1 - e) + 1
              ..color = color.withValues(alpha: 0.6 * (1 - e)),
          );
        },
      ),
    ),
  );
}

/// Un texto que sube flotando y se apaga.
void _float(Component parent, String label, Vector2 position, double size, Color color, {double delay = 0}) {
  final text = TextComponent(
    text: label,
    anchor: Anchor.center,
    position: position,
    textRenderer: TextPaint(
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: color,
        shadows: const [Shadow(color: Color(0x88FFFFFF), blurRadius: 4)],
      ),
    ),
  );
  text.position = keepOnScreen(parent, position, text.size, rise: 26);
  text.add(MoveByEffect(Vector2(0, -26), EffectController(duration: 1.3, startDelay: delay, curve: Curves.easeOut)));
  text.add(
    OpacityEffect.fadeOut(
      EffectController(duration: 0.5, startDelay: delay + 0.8, curve: Curves.easeIn),
      onComplete: text.removeFromParent,
    ),
  );
  parent.add(text);
}

/// Aciertos seguidos. Un muy bien o un perfecto la suman, un bien la sostiene
/// y un fallo la corta: perder la racha no castiga, solo deja de sonar.
class Streak {
  int count = 0;
  int best = 0;

  /// Anota [grade] (null es un fallo) y devuelve la racha actual.
  int hit(Grade? grade) {
    if (grade == null) {
      count = 0;
    } else if (grade != Grade.good) {
      count++;
      best = max(best, count);
    }
    return count;
  }

  void miss() => count = 0;
}

/// Las estrellas que se van ganando mientras se juega, para festejar cada una
/// en el momento y no recién al final.
class StarMilestones {
  final List<double> thresholds;
  int reached = 0;
  StarMilestones(this.thresholds);

  /// Si con [value] se ganó una estrella nueva, la festeja en [position].
  void update(double value, Component parent, Vector2 position) {
    final n = starsFor(value, thresholds);
    if (n <= reached) return;
    reached = n;
    _ripple(parent, position, Palette.lantern, 1.6);
    _float(parent, '★' * n, position, 30, Palette.lantern);
    SoundBoard.instance.play(Sfx.rainNote, variant: 2 + n, volume: 0.45);
    Haptics.medium();
  }
}

/// Un aviso de texto pintado en el lienzo que no salta: al cambiar, el anterior
/// se apaga y el nuevo se enciende (0,3 s en total); al quedar vacío, se apaga.
class FadingNote {
  static const fade = 0.3;
  String _text = '', _prev = '';
  double _at = -10;

  /// El texto a pintar ahora y su opacidad (0..1), con [t] el reloj del juego.
  (String, double) show(String text, double t) {
    if (text != _text) {
      // Si el cambio llega a mitad de un fundido, sigue desde lo que se veía.
      _prev = _text.isEmpty ? _prev : _text;
      _text = text;
      _at = t;
    }
    final k = ((t - _at) / fade).clamp(0.0, 1.0);
    if (_text.isEmpty) return (_prev, 1 - k);
    if (_prev.isEmpty || _prev == _text) return (_text, k);
    return k < 0.5 ? (_prev, 1 - 2 * k) : (_text, 2 * k - 1);
  }
}

/// Los últimos segundos de un reloj: un toc de bambú suave en 3, 2 y 1 para
/// que el final no llegue de sorpresa. [before] y [after] son el tiempo que
/// quedaba antes y después de este cuadro.
void lastSeconds(double before, double after) {
  final b = before.ceil(), a = after.ceil();
  if (a < b && a >= 1 && a <= 3) {
    SoundBoard.instance.play(Sfx.bambooTok, volume: 0.12 + 0.06 * (3 - a));
    Haptics.light();
  }
}
