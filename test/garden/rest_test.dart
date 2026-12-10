import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sandora/garden/economy.dart';
import 'package:sandora/garden/progress.dart';

import '../helpers.dart';

void main() {
  final balance = loadBalance();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Pasada la guía y los primeros días (ya hay descansos).
  Future<Progress> afterGuide(DateTime now) async {
    SharedPreferences.setMockInitialValues({'days.played': 4});
    final p = Progress.instance;
    await p.load(balance, now: now);
    p.advanceGuide(Guide.done);
    return p;
  }

  test('todos los minijuegos descansan 30 min después de la segunda partida del día', () async {
    final t0 = DateTime(2026, 11, 7, 10);
    final p = await afterGuide(t0);
    const games = [
      'stack',
      'sand',
      'rain',
      'pond',
      'shishi',
      'leaves',
      'moss',
      'bonsai',
      'enso',
      'bell',
      'matcha',
      'flute',
      'lanterns',
    ];
    for (final g in games) {
      expect(p.restsAfterPlay(g), isTrue, reason: g);
    }
    p.finishRun('sand', 2, now: t0);
    expect(p.restLeft('sand', now: t0), Duration.zero, reason: 'la primera del día no descansa');
    p.finishRun('sand', 2, now: t0);
    p.finishRun('rain', 2, now: t0);
    p.finishRun('rain', 2, now: t0);
    expect(p.restLeft('sand', now: t0), const Duration(minutes: 30));
    expect(p.restLeft('stack', now: t0), Duration.zero, reason: 'solo descansa lo jugado');
    expect(p.restLeft('rain', now: t0), const Duration(minutes: 30));
    expect(p.restLeft('sand', now: t0.add(const Duration(minutes: 29))), const Duration(minutes: 1));
    expect(p.restLeft('sand', now: t0.add(const Duration(minutes: 30))), Duration.zero);
    await p.load(balance, now: t0);
    expect(p.restLeft('sand', now: t0), const Duration(minutes: 30), reason: 'se guarda');
  });

  test('seguir ya cuesta un loto y sin lotos no se puede', () async {
    final t0 = DateTime(2026, 11, 7, 10);
    final p = await afterGuide(t0);
    p.finishRun('stack', 2, now: t0);
    p.finishRun('stack', 2, now: t0);
    p.lotus = 0;
    expect(p.skipRest('stack', now: t0), isFalse);
    p.lotus = 3;
    expect(p.skipRest('stack', now: t0), isTrue);
    expect(p.lotus, 3 - p.restSkipCost);
    expect(p.restLeft('stack', now: t0), Duration.zero);
    expect(p.skipRest('stack', now: t0), isFalse, reason: 'ya no descansa');
  });

  test('durante la guía del comienzo no hay descanso', () async {
    final t0 = DateTime(2026, 11, 7, 10);
    final p = Progress.instance;
    await p.load(balance, now: t0);
    p.finishRun('sand', 3, now: t0);
    expect(p.restLeft('sand', now: t0), Duration.zero);
  });

  test('los primeros días se juega seguido; después, al otro día se vuelve a contar', () async {
    final t0 = DateTime(2026, 11, 7, 10);
    final p = Progress.instance;
    await p.load(balance, now: t0);
    p.advanceGuide(Guide.done);
    expect(p.restStarted, isFalse, reason: 'día 1');
    for (var i = 0; i < 4; i++) {
      p.finishRun('sand', 3, now: t0);
    }
    expect(p.restLeft('sand', now: t0), Duration.zero);
    final day3 = t0.add(const Duration(days: 2));
    p.countDay(t0.add(const Duration(days: 1)));
    p.countDay(day3);
    expect(p.restStarted, isTrue);
    p.finishRun('sand', 3, now: day3);
    expect(p.restLeft('sand', now: day3), Duration.zero, reason: 'en el día nuevo, la primera no descansa');
    p.finishRun('sand', 3, now: day3);
    expect(p.restLeft('sand', now: day3), const Duration(minutes: 30));
    expect(p.nextRestEnd(now: day3)?.$1, 'sand');
  });

  test('los lugares que descansan no se cansan además', () {
    final eco = Economy(loadBalanceWith((root) => root['rest']['games'] = ['sand', 'stack']));
    final late = balance.repeats.i('fullRuns') + 1;
    expect(eco.reward('sand', 3, late).tired, isFalse);
    expect(eco.reward('stack', 3, late).tired, isFalse);
    expect(eco.reward('rain', 3, late).tired, isTrue);
  });
}
