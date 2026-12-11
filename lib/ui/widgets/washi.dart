import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../fx/sfx.dart';
import '../garden/scene_art.dart';
import '../theme/palette.dart';

/// Papel washi pintado: la textura con fibras y bordes tostados que usa la
/// caligrafía, para que paneles y botones parezcan parte del patio.
const washiTexture = 'assets/images/temple/bg_enso_paper.webp';

/// Las piezas pintadas del kit: qué parte del centro se estira (en píxeles de
/// la imagen) y, para las que no se ajustan a su alto o ancho, cuánto se
/// achica.
abstract final class _Art {
  static const panel = Rect.fromLTRB(100, 100, 620, 597);
  static const result = Rect.fromLTRB(150, 420, 570, 740);
  static const button = Rect.fromLTRB(110, 60, 610, 146);
  static const score = Rect.fromLTRB(120, 70, 480, 152);
  static const bar = Rect.fromLTRB(220, 60, 820, 100);
}

/// Pinta una pieza del kit en nine-slice. [fit] decide cuánto se achica:
/// fijo, para que entre justo a lo ancho o para que entre justo a lo alto.
class _NinePainter extends CustomPainter {
  final ui.Image img;
  final Rect slice;
  final double Function(ui.Image img, Size size) fit;
  _NinePainter(this.img, this.slice, this.fit);

  static double byHeight(ui.Image img, Size size) => img.height / size.height;
  static double byWidth(ui.Image img, Size size) => img.width / size.width;

  @override
  void paint(Canvas canvas, Size size) => drawArtNine(canvas, img, slice, Offset.zero & size, fit(img, size));

  @override
  bool shouldRepaint(_NinePainter old) => old.img != img || old.slice != slice;
}

/// Qué marco lleva una [WashiCard]: el panel con esquinas de bronce o la
/// tarjeta de resultado (bambú en las esquinas y bruma arriba, para las
/// estrellas).
enum WashiFrame { panel, result }

/// Una hoja de washi en su marco de madera pintado, para paneles y tarjetas.
class WashiCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding, margin;
  final double radius;
  final WashiFrame frame;
  const WashiCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(22, 22, 22, 14),
    this.margin = EdgeInsets.zero,
    this.radius = 22,
    this.frame = WashiFrame.panel,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final result = frame == WashiFrame.result;
    final art = SceneArt.instance[result ? 'ui_result' : 'ui_panel'];
    if (art != null) {
      return Container(
        margin: margin,
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 24, offset: Offset(0, 8))],
        ),
        child: CustomPaint(
          painter: result
              ? _NinePainter(art, _Art.result, _NinePainter.byWidth)
              : _NinePainter(art, _Art.panel, (_, _) => 3),
          child: Padding(padding: padding, child: child),
        ),
      );
    }
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: Palette.paper,
        borderRadius: r,
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 24, offset: Offset(0, 8))],
        image: const DecorationImage(image: AssetImage(washiTexture), fit: BoxFit.fill),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: r,
        border: Border.all(color: Palette.wood.withValues(alpha: 0.18), width: 1),
      ),
      padding: padding,
      child: child,
    );
  }
}

/// Una fila de papel para listas (ofertas, ampliaciones, jardines): aguada
/// clara con borde de madera; [glow] la tiñe de farol cuando ya está hecha.
class WashiTile extends StatelessWidget {
  final Widget child;
  final bool glow;
  final Color? border;
  final EdgeInsetsGeometry padding, margin;
  final VoidCallback? onTap;
  const WashiTile({
    super.key,
    required this.child,
    this.glow = false,
    this.border,
    this.padding = const EdgeInsets.all(12),
    this.margin = const EdgeInsets.symmetric(vertical: 4),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(16);
    final tile = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: glow ? Color.lerp(Palette.sandLight, Palette.lantern, 0.16) : Palette.sandLight.withValues(alpha: 0.75),
        borderRadius: r,
        image: const DecorationImage(image: AssetImage(washiTexture), fit: BoxFit.cover, opacity: 0.35),
        border: Border.all(color: border ?? Palette.wood.withValues(alpha: 0.16), width: border == null ? 1 : 1.5),
      ),
      child: child,
    );
    if (onTap == null) return tile;
    return Pressable(onTap: onTap, scale: 0.98, child: tile);
  }
}

/// Glifos de tinta, pintados a pincel en vez de los íconos de sistema.
enum InkGlyph { pause, back, close, replay, play, garden, edit, market }

/// Botón principal: un trazo ancho de tinta tibia sobre el papel. El
/// secundario ([quiet]) es solo la palabra en tinta; el de papel ([paper]),
/// una píldora de washi para apoyar sobre la escena sin robarle la mirada.
class InkButton extends StatefulWidget {
  final String label;

  /// Sin acción, el botón queda apagado (más claro y sin responder).
  final VoidCallback? onPressed;

  /// Apagado, por qué: tocarlo lo dice en un aviso en vez de no hacer nada.
  final String? whyNot;
  final InkGlyph? glyph;
  final bool quiet, paper, compact;
  final double height;
  const InkButton({super.key, required this.label, required this.onPressed, this.glyph, this.whyNot, this.height = 54})
    : quiet = false,
      paper = false,
      compact = false;

  /// El trazo principal, pero del ancho de la palabra: para filas y tarjetas.
  const InkButton.small({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.whyNot,
    this.height = 44,
  }) : quiet = false,
       paper = false,
       compact = true;

  const InkButton.quiet({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.whyNot,
    this.height = 44,
  }) : quiet = true,
       paper = false,
       compact = false;

  const InkButton.paper({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.whyNot,
    this.height = 44,
  }) : quiet = true,
       paper = true,
       compact = false;

  @override
  State<InkButton> createState() => _InkButtonState();
}

class _InkButtonState extends State<InkButton> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    // Sobre la madera clara del botón pintado, tinta; sobre el trazo, papel.
    final color = widget.quiet
        ? Palette.ink.withValues(alpha: 0.72)
        : SceneArt.instance['ui_button'] != null
        ? Palette.ink
        : Palette.sandLight;
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.glyph != null) ...[
          CustomPaint(size: const Size.square(20), painter: _GlyphPainter(widget.glyph!, color)),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            widget.label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: widget.quiet || widget.compact ? 16 : 18,
              fontWeight: widget.quiet ? FontWeight.w600 : FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ],
    );
    final on = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: on,
      label: widget.label,
      hint: on ? null : widget.whyNot,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _set(true) : null,
        onTapCancel: on ? () => _set(false) : null,
        onTapUp: on ? (_) => _set(false) : null,
        onTap: on
            ? () {
                Haptics.light();
                widget.onPressed!();
              }
            : widget.whyNot == null
            ? null
            : () {
                Haptics.light();
                showWashiToast(context, widget.whyNot!);
              },
        child: AnimatedOpacity(
          opacity: on ? 1 : 0.45,
          duration: const Duration(milliseconds: 150),
          child: AnimatedScale(
            scale: _down ? 0.96 : 1,
            duration: const Duration(milliseconds: 90),
            child: SizedBox(
              height: widget.height,
              width: widget.paper || widget.compact ? null : double.infinity,
              child: widget.paper
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: Palette.paper,
                        borderRadius: BorderRadius.circular(widget.height / 2),
                        image: const DecorationImage(image: AssetImage(washiTexture), fit: BoxFit.cover),
                        border: Border.all(color: Palette.wood.withValues(alpha: 0.25)),
                        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 10, offset: Offset(0, 3))],
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: label),
                      ),
                    )
                  : widget.quiet
                  ? Center(child: label)
                  : CustomPaint(
                      painter: switch (SceneArt.instance['ui_button']) {
                        final art? => _NinePainter(art, _Art.button, _NinePainter.byHeight),
                        null => _BrushFill(pressed: _down),
                      },
                      child: Center(
                        widthFactor: widget.compact ? 1 : null,
                        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: label),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El fondo del botón principal: una pincelada de tinta tibia con bordes
/// irregulares, más cargada abajo y con el pelo del pincel en los extremos.
class _BrushFill extends CustomPainter {
  final bool pressed;
  _BrushFill({required this.pressed});

  static const _base = Color(0xFFB8673A), _deep = Color(0xFF8A4526);

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height, w = size.width;
    final path = _wobblyCapsule(Rect.fromLTWH(0, 0, w, h), seed: 3, amp: min(1.6, h * 0.022));
    canvas.drawShadow(path, const Color(0xFF000000), pressed ? 2 : 5, false);
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: pressed ? [_deep, _deep] : [_base, _deep],
        ).createShader(Offset.zero & size),
    );
    // Vetas del pincel: pasadas finas más claras a lo largo del trazo.
    final rnd = Random(11);
    canvas.save();
    canvas.clipPath(path);
    for (var i = 0; i < 9; i++) {
      final y = h * (0.15 + 0.7 * rnd.nextDouble());
      final x0 = w * 0.04 * rnd.nextDouble(), x1 = w * (0.7 + 0.3 * rnd.nextDouble());
      canvas.drawLine(
        Offset(x0, y),
        Offset(x1, y + (rnd.nextDouble() - 0.5) * 3),
        Paint()
          ..color = const Color(0xFFF2C79A).withValues(alpha: 0.06 + 0.07 * rnd.nextDouble())
          ..strokeWidth = 1 + 2 * rnd.nextDouble()
          ..strokeCap = StrokeCap.round,
      );
    }
    // Brillo de tinta fresca arriba.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h * 0.45),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0x33FFF3E0), const Color(0x00FFF3E0)],
        ).createShader(Rect.fromLTWH(0, 0, w, h * 0.45)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BrushFill old) => old.pressed != pressed;
}

/// Una cápsula con el borde apenas tembloroso, como pintada a mano.
Path _wobblyCapsule(Rect r, {required int seed, double amp = 1.4}) {
  final rnd = Random(seed);
  final phases = [for (var i = 0; i < 3; i++) rnd.nextDouble() * 2 * pi];
  double wob(double a) => amp * (sin(a * 3 + phases[0]) + 0.6 * sin(a * 7 + phases[1]) + 0.3 * sin(a * 13 + phases[2]));
  final rad = r.height / 2;
  final path = Path();
  const n = 120;
  // Se recorre el contorno como una "pista": recta arriba, curva, recta abajo, curva.
  final straight = r.width - 2 * rad, perim = 2 * straight + 2 * pi * rad;
  for (var i = 0; i <= n; i++) {
    final s = perim * i / n;
    final a = 2 * pi * i / n;
    late Offset p, normal;
    if (s < straight) {
      p = Offset(r.left + rad + s, r.top);
      normal = const Offset(0, -1);
    } else if (s < straight + pi * rad) {
      final t = (s - straight) / rad - pi / 2;
      normal = Offset(cos(t), sin(t));
      p = Offset(r.right - rad, r.top + rad) + normal * rad;
    } else if (s < 2 * straight + pi * rad) {
      p = Offset(r.right - rad - (s - straight - pi * rad), r.bottom);
      normal = const Offset(0, 1);
    } else {
      final t = (s - 2 * straight - pi * rad) / rad + pi / 2;
      normal = Offset(cos(t), sin(t));
      p = Offset(r.left + rad, r.top + rad) + normal * rad;
    }
    final q = p + normal * (wob(a) - amp);
    i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
  }
  return path..close();
}

/// Los botones redondos que ya tienen su piedra pintada.
const _paintedGlyphs = {InkGlyph.pause: 'assets/images/ui/ui_pause.webp'};

/// Botón redondo de papel con un glifo de tinta (pausa, volver, cerrar). La
/// pausa es una piedra de río pintada con dos trazos de musgo.
class InkIconButton extends StatefulWidget {
  final InkGlyph glyph;
  final VoidCallback onPressed;
  final String? tooltip;
  final double size;
  const InkIconButton({super.key, required this.glyph, required this.onPressed, this.tooltip, this.size = 46});

  @override
  State<InkIconButton> createState() => _InkIconButtonState();
}

class _InkIconButtonState extends State<InkIconButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final painted = _paintedGlyphs[widget.glyph];
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: () {
        Haptics.light();
        widget.onPressed();
      },
      child: AnimatedScale(
        scale: _down ? 0.9 : 1,
        duration: const Duration(milliseconds: 90),
        child: painted != null
            ? Image.asset(painted, width: s * 1.15, height: s * 1.15, filterQuality: FilterQuality.medium)
            : Container(
                width: s,
                height: s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Palette.paper,
                  image: const DecorationImage(image: AssetImage(washiTexture), fit: BoxFit.cover),
                  border: Border.all(color: Palette.wood.withValues(alpha: 0.25)),
                  boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 10, offset: Offset(0, 3))],
                ),
                child: Center(
                  child: CustomPaint(
                    size: Size.square(s * 0.44),
                    painter: _GlyphPainter(widget.glyph, Palette.ink.withValues(alpha: 0.85)),
                  ),
                ),
              ),
      ),
    );
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: TapPad(
        child: widget.tooltip == null ? button : Tooltip(message: widget.tooltip!, child: button),
      ),
    );
  }
}

/// Pinta un glifo en una caja cuadrada, con trazos de pincel que se afinan.
class _GlyphPainter extends CustomPainter {
  final InkGlyph glyph;
  final Color color;
  _GlyphPainter(this.glyph, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width;
    Offset p(double x, double y) => Offset(x * u, y * u);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = u * 0.13;
    // Un trazo que empieza grueso y termina fino, como el pincel al levantarse.
    void brush(Offset a, Offset b) {
      for (var i = 0; i < 3; i++) {
        final k = i / 3;
        canvas.drawLine(a, Offset.lerp(a, b, 1 - 0.18 * k)!, stroke..strokeWidth = u * (0.15 - 0.035 * i));
      }
    }

    switch (glyph) {
      case InkGlyph.pause:
        brush(p(0.32, 0.12), p(0.3, 0.88));
        brush(p(0.7, 0.12), p(0.68, 0.88));
      case InkGlyph.close:
        brush(p(0.14, 0.14), p(0.86, 0.86));
        brush(p(0.86, 0.14), p(0.14, 0.86));
      case InkGlyph.back:
        brush(p(0.88, 0.52), p(0.14, 0.5));
        brush(p(0.14, 0.5), p(0.46, 0.18));
        brush(p(0.14, 0.5), p(0.46, 0.82));
      case InkGlyph.play:
        final tri = Path()
          ..moveTo(u * 0.26, u * 0.12)
          ..lineTo(u * 0.88, u * 0.5)
          ..lineTo(u * 0.26, u * 0.88)
          ..close();
        canvas.drawPath(tri, Paint()..color = color);
      case InkGlyph.replay:
        // Un ensō casi cerrado con la punta de flecha en el final.
        final rect = Rect.fromCircle(center: p(0.5, 0.52), radius: u * 0.36);
        canvas.drawArc(rect, -pi * 0.35, pi * 1.6, false, stroke..strokeWidth = u * 0.13);
        final end = p(0.5, 0.52) + Offset(cos(-pi * 0.35), sin(-pi * 0.35)) * u * 0.36;
        final head = Path()
          ..moveTo(end.dx + u * 0.02, end.dy - u * 0.26)
          ..lineTo(end.dx + u * 0.12, end.dy + u * 0.08)
          ..lineTo(end.dx - u * 0.2, end.dy + u * 0.02)
          ..close();
        canvas.drawPath(head, Paint()..color = color);
      case InkGlyph.garden:
        // Una piedra con su ondita de arena: volver al jardín.
        canvas.drawOval(Rect.fromLTRB(u * 0.22, u * 0.3, u * 0.78, u * 0.66), Paint()..color = color);
        brush(p(0.06, 0.84), p(0.94, 0.84));
      case InkGlyph.edit:
        // Un pincel en diagonal con su gota de tinta en la punta.
        brush(p(0.84, 0.16), p(0.3, 0.7));
        canvas.drawOval(
          Rect.fromCenter(center: p(0.22, 0.8), width: u * 0.22, height: u * 0.16),
          Paint()..color = color,
        );
      case InkGlyph.market:
        // El puesto: un toldo de dos aguas y el mostrador.
        brush(p(0.08, 0.38), p(0.5, 0.12));
        brush(p(0.5, 0.12), p(0.92, 0.38));
        brush(p(0.22, 0.4), p(0.22, 0.86));
        brush(p(0.78, 0.4), p(0.78, 0.86));
        brush(p(0.12, 0.62), p(0.88, 0.62));
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color;
}

/// Barra de progreso pintada: un surco de aguada clara y el trazo que lo
/// llena, tibio y con el borde irregular.
class BrushBar extends StatelessWidget {
  final double value;
  final double height;
  final Color color;
  const BrushBar({super.key, required this.value, this.height = 12, this.color = Palette.lantern});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _BrushBarPainter(value.clamp(0.0, 1.0), color)),
    );
  }
}

class _BrushBarPainter extends CustomPainter {
  final double value;
  final Color color;
  _BrushBarPainter(this.value, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final track = _wobblyCapsule(Offset.zero & size, seed: 5, amp: 0.7);
    canvas.drawPath(track, Paint()..color = Palette.sandShadow.withValues(alpha: 0.35));
    if (value <= 0) return;
    final w = max(size.height, size.width * value);
    final fill = _wobblyCapsule(Rect.fromLTWH(0, 0, w, size.height), seed: 9, amp: 0.8);
    final dark = Color.lerp(color, Palette.wood, 0.35)!;
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          colors: [color.withValues(alpha: 0.85), dark],
        ).createShader(Rect.fromLTWH(0, 0, w, size.height)),
    );
    // La punta del trazo, más cargada de tinta.
    canvas.drawCircle(
      Offset(w - size.height / 2, size.height / 2),
      size.height * 0.36,
      Paint()..color = dark.withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(_BrushBarPainter old) => old.value != value || old.color != color;
}

/// La barra de Calma y Serenidad: un surco tallado en piedra clara, con una
/// piedra de musgo en la punta, que se llena con un trazo tibio. Sin el arte,
/// la [BrushBar].
class StoneBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  const StoneBar({super.key, required this.value, this.color = Palette.lantern, this.height = 22});

  @override
  Widget build(BuildContext context) {
    final art = SceneArt.instance['ui_serenity_bar'];
    if (art == null) return BrushBar(value: value, color: color, height: height * 0.5);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _StoneBarPainter(art, value.clamp(0.0, 1.0), color)),
    );
  }
}

class _StoneBarPainter extends CustomPainter {
  final ui.Image art;
  final double value;
  final Color color;
  _StoneBarPainter(this.art, this.value, this.color);

  // El hueco del surco, en píxeles de la imagen (153 de alto).
  static const _left = 150.0, _right = 40.0, _top = 70.0, _bottom = 36.0;

  @override
  void paint(Canvas canvas, Size size) {
    final s = art.height / size.height;
    drawArtNine(canvas, art, _Art.bar, Offset.zero & size, s);
    if (value <= 0) return;
    final groove = Rect.fromLTRB(_left / s, _top / s, size.width - _right / s, size.height - _bottom / s);
    final w = max(groove.height, groove.width * value);
    final fill = RRect.fromRectAndRadius(
      Rect.fromLTWH(groove.left, groove.top, w, groove.height),
      Radius.circular(groove.height / 2),
    );
    final dark = Color.lerp(color, Palette.wood, 0.35)!;
    canvas.drawRRect(
      fill,
      Paint()..shader = LinearGradient(colors: [color.withValues(alpha: 0.9), dark]).createShader(fill.outerRect),
    );
    // Un brillo de agua arriba, para que parezca dentro de la piedra.
    canvas.drawLine(
      Offset(groove.left + groove.height * 0.6, groove.top + groove.height * 0.3),
      Offset(groove.left + w - groove.height * 0.6, groove.top + groove.height * 0.3),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = groove.height * 0.18
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_StoneBarPainter old) => old.value != value || old.color != color || old.art != art;
}

/// La placa de madera oscura con borde de piedra detrás del puntaje de los
/// minijuegos. El texto va claro encima.
class ScoreFrame extends StatelessWidget {
  final Widget child;
  const ScoreFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final art = SceneArt.instance['ui_score_frame'];
    final inner = DefaultTextStyle.merge(
      style: const TextStyle(color: Palette.paper),
      child: child,
    );
    if (art == null) return inner;
    return CustomPaint(
      painter: _NinePainter(art, _Art.score, (img, size) => img.height / max(size.height, 1)),
      child: Padding(padding: const EdgeInsets.fromLTRB(28, 10, 28, 12), child: inner),
    );
  }
}

/// Diálogo sobre papel washi, con un título y botones en columna.
Future<T?> showWashiDialog<T>(
  BuildContext context, {
  required String title,
  required List<Widget> actions,
  String? body,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: Palette.ink.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (context, _, _) => SafeArea(
      child: Center(
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: WashiCard(
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
                  if (body != null) ...[
                    const SizedBox(height: 8),
                    Text(body, style: Theme.of(context).textTheme.bodyMedium, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 22),
                  for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(height: 6), a],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, anim, _, child) {
      final t = Curves.easeOutCubic.transform(anim.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
      );
    },
  );
}

/// Elegir una hora sobre papel: dos ruedas en tinta, sin el reloj de Material.
Future<TimeOfDay?> showWashiTimePicker(
  BuildContext context, {
  required TimeOfDay initial,
  required String title,
  required String done,
}) {
  var picked = initial;
  final use24 = MediaQuery.alwaysUse24HourFormatOf(context);
  return showWashiSheet<TimeOfDay>(
    context,
    builder: (sheet) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: Theme.of(sheet).textTheme.titleLarge, textAlign: TextAlign.center),
          SizedBox(
            height: 180,
            child: CupertinoTheme(
              data: const CupertinoThemeData(
                textTheme: CupertinoTextThemeData(
                  dateTimePickerTextStyle: TextStyle(fontSize: 22, color: Palette.ink, fontWeight: FontWeight.w600),
                ),
              ),
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.time,
                use24hFormat: use24,
                minuteInterval: 5,
                initialDateTime: DateTime(2000, 1, 1, initial.hour, initial.minute - initial.minute % 5),
                onDateTimeChanged: (d) => picked = TimeOfDay(hour: d.hour, minute: d.minute),
              ),
            ),
          ),
          const SizedBox(height: 8),
          InkButton(label: done, height: 48, onPressed: () => Navigator.pop(sheet, picked)),
        ],
      ),
    ),
  );
}

/// Un aviso corto en una tira de papel washi, abajo de la pantalla. Suena un
/// punteo suave al aparecer (con [sound] en false, callado).
void showWashiToast(
  BuildContext context,
  String text, {
  Duration duration = const Duration(milliseconds: 2400),
  bool sound = true,
}) {
  if (sound) SoundBoard.instance.play(Sfx.pluck, volume: 0.2);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        duration: duration,
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: Palette.sandLight,
            borderRadius: BorderRadius.circular(18),
            image: const DecorationImage(image: AssetImage(washiTexture), fit: BoxFit.cover),
            border: Border.all(color: Palette.wood.withValues(alpha: 0.25)),
            boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 14, offset: Offset(0, 4))],
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Palette.ink, fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
}

/// Hoja que sube desde abajo, de papel washi, con una pincelada corta como
/// tirador. Reemplaza a la hoja de Material en todos los menús del jardín.
Future<T?> showWashiSheet<T>(BuildContext context, {required WidgetBuilder builder, bool isScrollControlled = false}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: Palette.ink.withValues(alpha: 0.38),
    // Sube despacio y se asienta, como el resto del juego (nada rebota).
    sheetAnimationStyle: AnimationStyle(
      duration: const Duration(milliseconds: 480),
      reverseDuration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (context) => _WashiSheet(child: Builder(builder: builder)),
  );
}

class _WashiSheet extends StatelessWidget {
  final Widget child;
  const _WashiSheet({required this.child});

  @override
  Widget build(BuildContext context) {
    const r = BorderRadius.vertical(top: Radius.circular(28));
    return Container(
      decoration: const BoxDecoration(
        color: Palette.paper,
        borderRadius: r,
        boxShadow: [BoxShadow(color: Color(0x44000000), blurRadius: 24, offset: Offset(0, -4))],
        image: DecorationImage(image: AssetImage(washiTexture), fit: BoxFit.cover, alignment: Alignment.topCenter),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: r,
        border: Border(top: BorderSide(color: Palette.wood.withValues(alpha: 0.22))),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.only(top: 30),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              child,
              const Positioned(
                top: -18,
                left: 0,
                right: 0,
                child: Center(
                  child: CustomPaint(size: Size(46, 6), painter: _HandlePainter()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// El tirador: un trazo corto de tinta aguada.
class _HandlePainter extends CustomPainter {
  const _HandlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      _wobblyCapsule(Offset.zero & size, seed: 2, amp: 0.4),
      Paint()..color = Palette.ink.withValues(alpha: 0.22),
    );
  }

  @override
  bool shouldRepaint(_HandlePainter old) => false;
}

/// Interruptor de papel: un surco de aguada y una piedrita de tinta que se
/// corre; encendido, el surco se llena con el trazo tibio del pincel.
class InkToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const InkToggle({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null
            ? null
            : () {
                Haptics.light();
                onChanged!(!value);
              },
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value ? 1 : 0),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => CustomPaint(
            size: const Size(52, 30),
            painter: _TogglePainter(t, enabled: onChanged != null),
          ),
        ),
      ),
    );
  }
}

class _TogglePainter extends CustomPainter {
  final double t;
  final bool enabled;
  _TogglePainter(this.t, {required this.enabled});

  @override
  void paint(Canvas canvas, Size size) {
    final track = Rect.fromLTWH(0, 5, size.width, size.height - 10);
    canvas.drawPath(
      _wobblyCapsule(track, seed: 4, amp: 0.6),
      Paint()..color = Palette.sandShadow.withValues(alpha: 0.45),
    );
    if (t > 0) {
      final fill = _wobblyCapsule(
        Rect.fromLTWH(0, 5, track.height + (size.width - track.height) * t, track.height),
        seed: 8,
        amp: 0.6,
      );
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            colors: [
              _BrushFill._base.withValues(alpha: 0.85 * t),
              _BrushFill._deep.withValues(alpha: t),
            ],
          ).createShader(track),
      );
    }
    final r = size.height / 2 - 2;
    final c = Offset(r + 2 + (size.width - 2 * r - 4) * t, size.height / 2);
    canvas.drawCircle(c + const Offset(0, 1.5), r, Paint()..color = const Color(0x33000000));
    canvas.drawCircle(c, r, Paint()..color = Palette.sandLight);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Palette.wood.withValues(alpha: 0.35),
    );
    if (!enabled) canvas.drawRect(Offset.zero & size, Paint()..color = Palette.paper.withValues(alpha: 0.5));
  }

  @override
  bool shouldRepaint(_TogglePainter old) => old.t != t || old.enabled != enabled;
}

/// Una línea de ajuste: el texto a la izquierda y el interruptor de papel.
class InkToggleRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const InkToggleRow({super.key, required this.title, this.subtitle, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onChanged == null
          ? null
          : () {
              Haptics.light();
              onChanged!(!value);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium),
                  if (subtitle != null)
                    Text(subtitle!, style: text.bodySmall?.copyWith(color: Palette.ink.withValues(alpha: 0.6))),
                ],
              ),
            ),
            const SizedBox(width: 12),
            IgnorePointer(
              child: InkToggle(value: value, onChanged: onChanged),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opción para elegir entre varias: una píldora de papel que, elegida, se
/// vuelve el trazo tibio del pincel.
class InkChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Ícono pintado (`icon_*`) a la izquierda del texto, si existe el arte.
  final String? art;
  const InkChip({super.key, required this.label, required this.selected, required this.onTap, this.art});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 15,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
      color: selected ? Palette.sandLight : Palette.ink.withValues(alpha: 0.72),
    );
    final icon = art == null ? null : SceneArt.instance[art!];
    final label = Padding(
      padding: EdgeInsets.only(left: icon != null ? 10 : 16, right: 16),
      child: Center(
        widthFactor: 1,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              SizedBox.square(dimension: 24, child: CustomPaint(painter: _ChipArt(icon))),
              const SizedBox(width: 6),
            ],
            Text(this.label, style: style),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!selected) Haptics.light();
          onTap();
        },
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: SizedBox(
            key: ValueKey(selected),
            height: 44,
            child: selected
                ? CustomPaint(painter: _BrushFill(pressed: false), child: label)
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: Palette.sandLight.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(19),
                      border: Border.all(color: Palette.wood.withValues(alpha: 0.28)),
                    ),
                    child: label,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Cualquier cosa tocable del juego: se hunde un poco al apoyar el dedo, da un
/// roce háptico y, si se pide, un toque de sonido. Así todos los botones
/// responden igual, aunque cada uno se dibuje a su manera.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Cuánto se achica al apoyar (0.94 = 6 %).
  final double scale;

  /// Un toque de sonido al soltar (null = mudo, porque la acción ya suena).
  final double? tapVolume;

  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = 0.94, this.tapVolume});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    return TapPad(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _set(true) : null,
        onTapCancel: on ? () => _set(false) : null,
        onTapUp: on ? (_) => _set(false) : null,
        onTap: on
            ? () {
                Haptics.light();
                if (widget.tapVolume != null) SoundBoard.instance.play(Sfx.uiTap, volume: widget.tapVolume!);
                widget.onTap!();
              }
            : null,
        onLongPress: widget.onLongPress,
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Algo chico que se toca como si midiera al menos [min] de lado: el área del
/// dedo crece alrededor sin mover nada en pantalla (guía de iOS: 44 pt). Solo
/// alcanza hasta donde llegue el padre.
class TapPad extends SingleChildRenderObjectWidget {
  final double min;
  const TapPad({super.key, this.min = 44, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTapPad(min);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderTapPad).min = min;
}

class _RenderTapPad extends RenderProxyBox {
  double min;
  _RenderTapPad(this.min);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final dx = max(0.0, (min - size.width) / 2), dy = max(0.0, (min - size.height) / 2);
    if (!Rect.fromLTRB(-dx, -dy, size.width + dx, size.height + dy).contains(position)) return false;
    final child = this.child;
    if (child == null) return false;
    // Fuera del dibujo, el toque va al borde más cercano.
    // (apenas adentro: el borde de abajo y el derecho no cuentan como adentro).
    final at = Offset(
      position.dx.clamp(0.0, max(0.0, size.width - 0.01)),
      position.dy.clamp(0.0, max(0.0, size.height - 0.01)),
    );
    if (child.hitTest(result, position: at)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}

/// Lo que se lleva con el dedo al arrastrar: un poco más grande y con sombra,
/// como levantado del tablero.
Widget liftedFeedback(Widget child) => Transform.scale(
  scale: 1.1,
  child: DecoratedBox(
    decoration: const BoxDecoration(
      boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 18, spreadRadius: -4, offset: Offset(0, 10))],
    ),
    child: child,
  ),
);

/// El ícono pintado de un [InkChip], centrado sin deformar.
class _ChipArt extends CustomPainter {
  final ui.Image img;
  _ChipArt(this.img);

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final r = artRectIn(img, box);
    drawArt(
      canvas,
      img,
      r.translate(0, -(size.height - r.height) / 2),
      paint: Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_ChipArt old) => old.img != img;
}
