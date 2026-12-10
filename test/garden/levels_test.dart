import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sandora/garden/economy.dart';
import 'package:sandora/garden/levels.dart';
import 'package:sandora/garden/meditation_rules.dart';
import 'package:sandora/garden/progress.dart';

import '../helpers.dart';

void main() {
  final balance = loadBalance();
  final levels = LevelRules(balance);
  final med = MeditationRules(balance);

  test('curva de nivel: 60 para el 2, +40 % por nivel, con tope', () {
    expect(levels.calmToReach(1), 0);
    expect(levels.calmToReach(2), 60);
    expect(levels.calmToReach(3), 144);
    expect(levels.levelFor(0), 1);
    expect(levels.levelFor(143), 2);
    expect(levels.levelFor(144), 3);
    final step = balance.level.i('maxStep');
    expect(levels.calmToReach(31) - levels.calmToReach(30), step);
    expect(levels.progress(102), closeTo(0.5, 0.01));
  });

  test('ritmo: el nivel 5 llega entre el día 3 y el 4 (GDD)', () {
    // 2 o 3 sesiones por día de ~3 partidas con 1 o 2 estrellas.
    final perDay = 8 * levels.calmFor(1.5.round());
    final day = (levels.calmToReach(levels.meditationLevel) / perDay).ceil();
    expect(day, inInclusiveRange(2, 4));
  });

  test('cada ampliación pide nivel y tiene costo; los niveles suben', () {
    expect(levels.expansions, isNotEmpty);
    var last = 0;
    for (final e in levels.expansions.where((e) => e.zone)) {
      expect(e.level, greaterThan(last));
      last = e.level;
    }
    expect(levels.expansions.every((e) => e.pebbles > 0), isTrue);
    expect(levels.unlocksAt(levels.meditationLevel), contains('meditation'));
  });

  test('meditar: más tiempo, más puntos; cortar cobra por minuto; techo diario', () {
    final five = med.reward(5, 5, 0), twenty = med.reward(20, 20, 0);
    expect(five.complete, isTrue);
    expect(twenty.pebbles, greaterThan(five.pebbles * 4), reason: 'premia sesiones largas');
    final cut = med.reward(4, 10, 0);
    expect(cut.complete, isFalse);
    expect(cut.pebbles, lessThan(med.reward(5, 5, 0).pebbles));
    final capped = med.reward(10, 10, 15);
    expect(capped.capped, isTrue);
    expect(capped.minutes, 5);
    expect(med.reward(10, 10, 20).pebbles, 0);
  });

  test('meditar 1 minuto: completa, paga menos que 3 y cuenta para la racha', () {
    final one = med.reward(1, 1, 0), three = med.reward(3, 3, 0);
    expect(med.durations.first, 1);
    expect(one.complete, isTrue);
    expect(one.pebbles, greaterThan(0));
    expect(one.pebbles, lessThan(three.pebbles));
    expect(balance.meditation.i('streakMinMinutes'), 1);
  });

  test('racha de meditación: perdona un día por semana', () {
    var s = med.nextStreak(today: 100, lastDay: 99, streak: 3, graceDay: null);
    expect(s.streak, 4);
    s = med.nextStreak(today: 102, lastDay: 100, streak: 4, graceDay: null);
    expect((s.streak, s.graceDay), (5, 102));
    s = med.nextStreak(today: 105, lastDay: 103, streak: 6, graceDay: 102);
    expect(s.streak, 1, reason: 'el perdón ya se usó esta semana');
    expect(med.nextStreak(today: 110, lastDay: 100, streak: 9, graceDay: null).streak, 1);
  });

  group('Progress', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('las partidas dan Calma y suben de nivel', () async {
      final p = Progress.instance;
      final day = DateTime(2026, 10, 27, 10);
      await p.load(balance, now: day);
      expect(p.level, 1);
      final r1 = p.finishRun('rain', 3, now: day);
      expect(r1.calm, 40);
      expect(r1.newLevel, isNull);
      final r2 = p.finishRun('sand', 2, now: day);
      expect(r2.newLevel, 2);
    });

    test('el nombre del jardín se limpia, se recorta y se guarda', () async {
      final p = Progress.instance;
      await p.load(balance);
      expect(p.gardenName, isNull);
      p.renameGarden('  Jardín   de la   Bruma ');
      expect(p.gardenName, 'Jardín de la Bruma');
      p.renameGarden('x' * 40);
      expect(p.gardenName!.length, Progress.gardenNameMax);
      p.markGardenNameOffered();
      await p.load(balance);
      expect(p.gardenName, 'x' * Progress.gardenNameMax);
      expect(p.gardenNameOffered, isTrue);
      p.renameGarden('   ');
      expect(p.gardenName, isNull);
    });

    test('los días de juego cuentan una vez por día y abren minijuegos', () async {
      final p = Progress.instance;
      await p.load(balance, now: DateTime(2026, 10, 27, 10));
      expect(p.daysPlayed, 1);
      expect(p.gameUnlocked('sand'), isTrue);
      expect(p.gameUnlocked('leaves'), isFalse);
      p.countDay(DateTime(2026, 10, 27, 22));
      expect(p.daysPlayed, 1, reason: 'el mismo día no suma');
      // Un día sin jugar no cuenta: el siguiente que se abre es el día 2.
      await p.load(balance, now: DateTime(2026, 10, 29, 9));
      expect(p.daysPlayed, 2);
      expect(p.gameUnlocked('leaves'), isTrue);
      expect(p.gameUnlocked('moss'), isFalse);
      expect(p.gameUnlocked('shishi'), isFalse, reason: 'el Shishi lo abre el nivel 4');
      expect(p.newUnlocks(['sand', 'leaves', 'moss']), ['leaves']);
      p.markUnlocksSeen(['leaves']);
      expect(p.newUnlocks(['leaves']), isEmpty);
      p.calm = p.levels.calmToReach(4);
      expect(p.gameUnlocked('shishi'), isTrue);
      expect(p.gamesAtLevel(4), contains('shishi'));
    });

    test('el Estanque de lotos se abre al comprar el Estanque', () async {
      final p = Progress.instance;
      await p.load(balance);
      expect(p.unlockZone('pond')?.level, 7);
      expect(p.gameUnlocked('pond'), isFalse);
      p.expansions.add('pond');
      expect(p.gameUnlocked('pond'), isTrue);
      expect(p.newUnlocks(['pond']), ['pond']);
    });

    test('una ampliación necesita el nivel y los tokens', () async {
      final p = Progress.instance;
      final day = DateTime(2026, 10, 27, 10);
      await p.load(balance, now: day);
      final patio = p.levels.expansions.firstWhere((e) => e.id == 'patio1');
      p.pebbles = 1000;
      p.essences[Essence.sand] = 100;
      expect(p.canBuy(patio), isFalse, reason: 'nivel 1');
      p.calm = p.levels.calmToReach(patio.level);
      expect(p.buyExpansion(patio), isTrue);
      expect(p.patioSize, 1);
      expect(p.pebbles, 1000 - patio.pebbles);
      expect(p.buyExpansion(patio), isFalse, reason: 'ya está');
    });

    test('meditación con reloj real: se cobra al reabrir si terminó con la app cerrada', () async {
      final p = Progress.instance;
      final start = DateTime(2026, 10, 27, 8);
      await p.load(balance, now: start);
      p.startMeditation(10, now: start);
      await p.load(balance, now: start.add(const Duration(minutes: 30)));
      expect(p.meditationStartedAt, isNull);
      expect(p.essences[Essence.light], med.reward(10, 10, 0).light);
      expect(p.meditationMinutesLeft(now: start.add(const Duration(minutes: 31))), 10);
      expect(p.meditationStreak, 1);
    });

    test('racha: cuenco a los 7 días, cojín a los 14, farol a los 21 y nada más', () async {
      final p = Progress.instance;
      final first = DateTime(2026, 10, 1, 8);
      await p.load(balance, now: first);
      final got = <String?>[];
      for (var d = 0; d < 28; d++) {
        final day = first.add(Duration(days: d));
        p.startMeditation(3, now: day);
        got.add(p.finishMeditation(now: day.add(const Duration(minutes: 3))).object);
      }
      expect(p.meditationStreak, 28);
      expect(got.whereType<String>(), ['bowl', 'cushion', 'lantern']);
      expect(got[6], 'bowl');
      expect(got[13], 'cushion');
      expect(got[20], 'lantern');
      await p.load(balance, now: first.add(const Duration(days: 28)));
      expect(p.streakObjects, ['bowl', 'cushion', 'lantern'], reason: 'se guardan');
    });

    test('racha: dos sesiones el mismo día no adelantan el objeto', () async {
      final p = Progress.instance;
      final first = DateTime(2026, 10, 1, 8);
      await p.load(balance, now: first);
      for (var d = 0; d < 7; d++) {
        final day = first.add(Duration(days: d));
        for (final h in [0, 2]) {
          p.startMeditation(3, now: day.add(Duration(hours: h)));
          p.finishMeditation(now: day.add(Duration(hours: h, minutes: 3)));
        }
      }
      expect(p.streakObjects, ['bowl']);
    });
  });

  test('la próxima meta: comprar, juntar o subir de nivel', () {
    final first = levels.expansions.where((e) => e.ready).reduce((a, b) => a.level <= b.level ? a : b);
    // Antes de llegar a nada, la meta es el próximo nivel con algo nuevo.
    final start = levels.nextGoal(0, {}, (_) => true)!;
    expect(start.kind, GoalKind.reach);
    expect(start.level, greaterThan(1));
    // Con el nivel justo: se puede comprar o falta juntar, según el bolsillo.
    final calm = levels.calmToReach(first.level);
    expect(levels.nextGoal(calm, {}, (_) => true)!.kind, GoalKind.buy);
    expect(levels.nextGoal(calm, {}, (_) => false)!.kind, GoalKind.gather);
    // Con todo comprado no queda meta.
    final all = {for (final e in levels.expansions) e.id};
    expect(levels.nextGoal(levels.calmToReach(60), all, (_) => true), isNull);
  });
}
