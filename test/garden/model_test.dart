import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sandora/garden/decor.dart';
import 'package:sandora/garden/levels.dart';
import 'package:sandora/garden/progress.dart';

import '../helpers.dart';

void main() {
  final balance = loadBalance();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<Progress> rich() async {
    final p = Progress.instance;
    await p.load(balance);
    p.calm = p.levels.calmToReach(20);
    p.pebbles = 100000;
    for (final e in p.essences.keys) {
      p.essences[e] = 10000;
    }
    p.lotus = 100;
    // Las pruebas de compra van con la compra armada (la etapa de prueba del
    // juego abre todo).
    p.modelRules.openAll = false;
    return p;
  }

  Expansion patio(Progress p, String id) => p.levels.expansions.firstWhere((e) => e.id == id);

  test('sin ampliar el patio solo está el bloque del medio; cada patio abre lo suyo en las tres vistas', () async {
    final p = Progress.instance;
    await p.load(balance);
    final m = p.modelRules;
    expect(m.openAll, isFalse);
    for (var s = 0; s < ModelRules.sides; s++) {
      for (var c = 0; c < m.cells; c++) {
        expect(p.parcelOpen(s, c), m.start.contains(c), reason: '$s/$c');
      }
    }
    expect(p.parcelPatio(m.patios['patio1']!.first), 'patio1');
    expect(p.parcelPatio(m.start.first), isNull);
    p.calm = p.levels.calmToReach(20);
    p.pebbles = 100000;
    for (final e in p.essences.keys) {
      p.essences[e] = 10000;
    }
    expect(p.buyExpansion(patio(p, 'patio1')), isTrue);
    for (var s = 0; s < ModelRules.sides; s++) {
      for (final c in m.patios['patio1']!) {
        expect(p.parcelOpen(s, c), isTrue);
      }
      for (final c in m.patios['patio2']!) {
        expect(p.parcelOpen(s, c), isFalse);
      }
    }
    expect(p.buyExpansion(patio(p, 'patio2')), isTrue);
    await p.load(balance);
    for (var c = 0; c < m.cells; c++) {
      expect(p.parcelOpen(1, c), isTrue, reason: 'se guarda');
    }
  });

  test('las reglas de la maqueta son coherentes', () {
    final m = ModelRules(balance);
    expect(m.feet.length, ModelRules.sides);
    for (var s = 0; s < ModelRules.sides; s++) {
      expect(m.feet[s].length, m.cells);
      for (var c = m.cols; c < m.cells; c++) {
        expect(m.foot(s, c).$2, greaterThan(m.foot(s, c - m.cols).$2), reason: 'la fila 0 es la del fondo ($s, $c)');
      }
      for (var c = 0; c < m.cells; c++) {
        final (x, y) = m.foot(s, c);
        expect(x, inInclusiveRange(0.05, 0.95), reason: 'el pie queda dentro de la vista');
        expect(y, inInclusiveRange(0.55, 0.95));
        if (m.col(c) > 0) expect(x, greaterThan(m.foot(s, c - 1).$1), reason: 'la columna 0 es la de la izquierda');
      }
    }
    expect(m.start.every((c) => c >= 0 && c < m.cells), isTrue);
    final all = [...m.start, for (final cells in m.patios.values) ...cells];
    expect(all.toSet().length, all.length, reason: 'cada parcela la abre uno solo');
    expect(all.toSet(), {for (var c = 0; c < m.cells; c++) c}, reason: 'con los dos patios se abren todas');
    expect(m.block(m.start.reduce(min), 2).toSet(), m.start.toSet(), reason: 'al empezar entra una grande');
    final ids = LevelRules(balance).expansions.map((e) => e.id);
    for (final id in m.patios.keys) {
      expect(ids, contains(id));
    }
  });

  test('no se pone en una parcela cerrada ni ocupada; mover a una ocupada las intercambia', () async {
    final p = await rich();
    final a = p.decorRules.items[0], b = p.decorRules.items[1];
    p.buyDecor(a);
    p.buyDecor(b);
    final closed = [for (var c = 0; c < p.modelRules.cells; c++) c].firstWhere((c) => !p.parcelOpen(2, c));
    final [c1, c2, ...] = p.modelRules.start;
    expect(p.placeDecor(a.id, 2, closed), isNull);
    final ia = p.placeDecor(a.id, 2, c1)!;
    expect(p.placeDecor(b.id, 2, c1), isNull, reason: 'ocupada');
    final ib = p.placeDecor(b.id, 2, c2)!;
    expect(p.moveDecor(ia, closed), isFalse);
    expect(p.moveDecor(ia, c2), isTrue);
    expect(p.decorAt(2, c2), ia);
    expect(p.decorAt(2, c1), ib);
  });

  test('las parcelas son de cada jardín', () async {
    final p = await rich();
    final c = p.modelRules.patios['patio1']!.first;
    expect(p.buyExpansion(patio(p, 'patio1')), isTrue);
    expect(p.parcelOpen(0, c), isTrue);
    p.lotus = p.gardenCost;
    expect(await p.buyGarden(), isTrue);
    expect(p.parcelOpen(0, c), isFalse);
    await p.switchGarden(0);
    expect(p.parcelOpen(0, c), isTrue);
  });

  test('lo que estaba puesto donde ahora hace falta un patio se queda ahí', () async {
    final m = ModelRules(balance);
    final back = m.patios['patio2']!.first;
    SharedPreferences.setMockInitialValues({
      'decor': jsonEncode([
        ['step', 0, 500, 800, back],
      ]),
    });
    final p = Progress.instance;
    await p.load(balance);
    expect(p.decor.single.cell, back);
    expect(p.parcelOpen(0, back), isTrue);
    expect(p.parcelOpen(1, back), isFalse, reason: 'solo esa');
  });

  test('lo puesto antes de la maqueta pasa a la parcela libre más cercana, sin perder nada', () async {
    final m = ModelRules(balance);
    // Nueve en el patio, guardadas con el formato viejo (sin parcela), y una en la caja.
    final old = [
      for (var i = 0; i < 9; i++) ['step', 0, 200 + 70 * i, 900],
      ['rocks', 1, 840, 930],
      ['moss', -1, 0, 0],
    ];
    SharedPreferences.setMockInitialValues({'decor': jsonEncode(old)});
    final p = Progress.instance;
    await p.load(balance);
    final placed = p.decor.where((d) => d.placed).toList();
    expect(placed.length, 10, reason: 'ninguna vuelve a la caja');
    expect(p.decor.where((d) => !d.placed).single.id, 'moss');
    for (final d in placed) {
      expect(d.cell, isNotNull);
      expect(p.parcelOpen(d.side!, d.cell!), isTrue);
    }
    final patio = placed.where((d) => d.side == 0).map((d) => d.cell).toSet();
    expect(patio.length, 9, reason: 'cada una en su parcela');
    expect(p.parcels[0].length, greaterThanOrEqualTo(9), reason: 'se abrieron las que hacían falta, sin cobrar');
    final rocks = placed.firstWhere((d) => d.side == 1);
    expect(rocks.cell, m.nearest(1, 0.84, 0.93, m.start), reason: 'la más cercana entre las abiertas');
    // Ya migrado, no se mueve más.
    final cells = [for (final d in p.decor) d.cell];
    await p.load(balance);
    expect([for (final d in p.decor) d.cell], cells);
  });

  test('una pieza se da vuelta y queda así al volver a abrir', () async {
    final p = await rich();
    final a = p.decorRules.items[0];
    p.buyDecor(a);
    final i = p.placeDecor(a.id, 0, p.modelRules.start.first)!;
    expect(p.decor[i].flip, isFalse);
    p.flipDecor(i);
    expect(p.decor[i].flip, isTrue);
    await p.load(balance);
    expect(p.decor[i].flip, isTrue, reason: 'se guarda');
    p.flipDecor(i);
    await p.load(balance);
    expect(p.decor[i].flip, isFalse);
  });

  test('las piezas grandes toman 2×2: se corren hacia adentro y al moverlas las chicas pasan a lo que dejan', () async {
    final p = await rich();
    p.modelRules.openAll = true;
    final m = p.modelRules;
    final big = p.decorRules.byId('bridge')!, small = p.decorRules.items.firstWhere((d) => !d.big);
    expect(big.span, 2);
    p.buyDecor(big);
    p.buyDecor(small);
    p.buyDecor(small);
    // Soltada en la esquina de atrás a la derecha, el bloque se corre adentro.
    final ib = p.placeDecor(big.id, 0, m.cols - 1)!;
    expect(p.decor[ib].cell, m.cols - 2);
    expect(p.cellsOf(p.decor[ib]), [m.cols - 2, m.cols - 1, 2 * m.cols - 2, 2 * m.cols - 1]);
    for (final c in p.cellsOf(p.decor[ib])) {
      expect(p.decorAt(0, c), ib);
    }
    expect(p.placeDecor(small.id, 0, 2 * m.cols - 1), isNull, reason: 'la ocupa la grande');
    final s1 = p.placeDecor(small.id, 0, 0)!, s2 = p.placeDecor(small.id, 0, m.cols + 1)!;
    expect(p.moveDecor(s1, m.cols - 1), isFalse, reason: 'una chica no se mete en una grande');
    expect(p.moveDecor(ib, 0), isTrue);
    expect(p.cellsOf(p.decor[ib]), [0, 1, m.cols, m.cols + 1]);
    final freed = {m.cols - 2, m.cols - 1, 2 * m.cols - 2, 2 * m.cols - 1};
    expect(
      freed.containsAll([p.decor[s1].cell, p.decor[s2].cell]),
      isTrue,
      reason: 'las chicas van a lo que se liberó',
    );
    expect(p.decor[s1].cell, isNot(p.decor[s2].cell));
    // Se guarda con la parcela de arriba a la izquierda.
    await p.load(balance);
    expect(p.cellsOf(p.decor[ib]), [0, 1, m.cols, m.cols + 1]);
  });

  test('una grande guardada donde ya no entra se corre a un bloque libre, sin pisar a nadie', () async {
    // Guardadas cuando ocupaban una parcela: el puente en la esquina y una
    // piedra donde caería su bloque.
    SharedPreferences.setMockInitialValues({
      'decor': jsonEncode([
        ['bridge', 0, 500, 800, 3],
        ['step', 0, 500, 800, 6],
      ]),
    });
    final p = Progress.instance;
    await p.load(balance);
    final bridge = p.decor.firstWhere((d) => d.id == 'bridge'), step = p.decor.firstWhere((d) => d.id == 'step');
    expect(bridge.placed, isTrue);
    expect(p.cellsOf(bridge).length, 4);
    expect(p.cellsOf(bridge).contains(step.cell), isFalse);
    for (final c in p.cellsOf(bridge)) {
      expect(p.parcelOpen(0, c), isTrue);
    }
  });
}
