import 'package:flutter/painting.dart';

/// Textos ya armados para los juegos que pintan a mano: el mismo cartel se
/// pinta cuadro a cuadro y armarlo cada vez es lo más caro del cuadro. Se
/// guardan los últimos usados; la transparencia va en pasos de 1/20, así un
/// cartel que se apaga reusa los suyos en vez de armar uno por cuadro.
class CanvasText {
  CanvasText._();

  static final _cache = <(String, TextStyle, double, TextAlign), TextPainter>{};
  static const _max = 96;

  /// El texto armado para [s] con [style] y [maxWidth].
  static TextPainter of(
    String s,
    TextStyle style, {
    double maxWidth = double.infinity,
    TextAlign align = TextAlign.center,
  }) {
    final key = (s, style, maxWidth, align);
    final hit = _cache.remove(key);
    if (hit != null) return _cache[key] = hit;
    if (_cache.length >= _max) _cache.remove(_cache.keys.first)?.dispose();
    return _cache[key] = TextPainter(
      text: TextSpan(text: s, style: style),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
  }

  /// Pinta [s] centrado en [center]; [alpha] multiplica la del color del
  /// estilo. Devuelve el texto armado (null si no se ve).
  static TextPainter? paint(
    Canvas canvas,
    String s,
    Offset center,
    TextStyle style, {
    double maxWidth = double.infinity,
    double alpha = 1,
  }) {
    final q = (alpha.clamp(0.0, 1.0) * 20).round() / 20;
    if (q <= 0) return null;
    final base = style.color ?? const Color(0xFF000000);
    final tp = of(
      s,
      q == 1 ? style : style.copyWith(color: base.withValues(alpha: base.a * q)),
      maxWidth: maxWidth,
    );
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    return tp;
  }

  /// Para los tests.
  static int get cached => _cache.length;
}
