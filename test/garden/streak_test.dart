import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sandora/garden/progress.dart';

import '../helpers.dart';

void main() {
  final balance = loadBalance();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('la racha suma un día por día seguido, perdona uno salteado y se corta con dos', () async {
    final d0 = DateTime(2026, 12, 1, 10);
    final p = Progress.instance;
    await p.load(balance, now: d0);
    expect(p.loginStreak, 1);
    p.countDay(d0.add(const Duration(hours: 8)));
    expect(p.loginStreak, 1, reason: 'el mismo día no suma');
    p.countDay(d0.add(const Duration(days: 1)));
    expect(p.loginStreak, 2);
    // Se faltó un día: la racha espera.
    p.countDay(d0.add(const Duration(days: 3)));
    expect(p.loginStreak, 3);
    await p.load(balance, now: d0.add(const Duration(days: 3)));
    expect(p.loginStreak, 3, reason: 'se guarda');
    // Dos días sin entrar: vuelve a empezar.
    p.countDay(d0.add(const Duration(days: 6)));
    expect(p.loginStreak, 1);
  });

  test('cada día de la racha da su regalo una sola vez, en ciclo', () async {
    final d0 = DateTime(2026, 12, 1, 10);
    final p = Progress.instance;
    await p.load(balance, now: d0);
    final week = p.streakGifts.length;
    expect(p.streakGiftFor(week + 1), p.streakGiftFor(1));
    expect(p.streakGiftReady, isTrue);
    final before = {for (final k in p.streakGiftFor(1).keys) k: p.walletOf(k)};
    expect(p.claimStreakGift(), p.streakGiftFor(1));
    for (final e in p.streakGiftFor(1).entries) {
      expect(p.walletOf(e.key), before[e.key]! + e.value);
    }
    expect(p.streakGiftReady, isFalse);
    expect(p.claimStreakGift(), isNull, reason: 'una vez por día');
    p.countDay(d0.add(const Duration(days: 1)));
    expect(p.streakGiftReady, isTrue);
    expect(p.claimStreakGift(), p.streakGiftFor(2));
    await p.load(balance, now: d0.add(const Duration(days: 1)));
    expect(p.streakGiftReady, isFalse, reason: 'se guarda que ya se recibió');
  });
}
