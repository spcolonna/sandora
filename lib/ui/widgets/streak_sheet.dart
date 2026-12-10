import 'package:flutter/material.dart';

import '../../garden/progress.dart';
import '../../i18n/i18n.dart';
import '../fx/calm.dart';
import '../fx/sfx.dart';
import '../theme/palette.dart';
import 'currency.dart';
import 'washi.dart';

/// La racha de días seguidos: siete piedras (una semana del ciclo de
/// regalos), las pasadas marcadas y la de hoy encendida, con su regalo para
/// recibir. Se cierra sola al recibirlo.
Future<void> showStreakSheet(BuildContext context) {
  return showWashiSheet(
    context,
    builder: (context) {
      final p = Progress.instance;
      final n = p.loginStreak;
      final week = p.streakGifts.length;
      final today = (n - 1) % week;
      // El primer día de la racha de esta semana del ciclo.
      final first = n - today;
      final text = Theme.of(context).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(n == 1 ? 'streak.first' : 'streak.title', {'n': n}),
                style: text.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                tr('streak.hint'),
                style: text.bodySmall?.copyWith(color: Palette.ink.withValues(alpha: 0.6)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  for (var i = 0; i < week; i++)
                    Expanded(
                      child: CalmAppear(
                        delay: Duration(milliseconds: 60 * i),
                        rise: 6,
                        child: _Stone(
                          day: first + i,
                          gift: p.streakGiftFor(first + i),
                          state: i < today
                              ? _StoneState.past
                              : i == today
                              ? _StoneState.today
                              : _StoneState.next,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              InkButton(
                label: tr('streak.claim'),
                onPressed: () {
                  if (p.claimStreakGift() != null) {
                    SoundBoard.instance.play(Sfx.great, volume: 0.6);
                    Haptics.medium();
                  }
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

enum _StoneState { past, today, next }

class _Stone extends StatelessWidget {
  final int day;
  final Map<String, int> gift;
  final _StoneState state;
  const _Stone({required this.day, required this.gift, required this.state});

  @override
  Widget build(BuildContext context) {
    final lit = state == _StoneState.today;
    final past = state == _StoneState.past;
    final main = gift.entries.first;
    return Opacity(
      opacity: state == _StoneState.next ? 0.55 : 1,
      child: Column(
        children: [
          AnimatedContainer(
            duration: Calm.appear,
            width: lit ? 44 : 36,
            height: lit ? 44 : 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: lit
                  ? Palette.lantern
                  : past
                  ? Palette.moss.withValues(alpha: 0.75)
                  : Palette.sandShadow.withValues(alpha: 0.35),
              boxShadow: [if (lit) BoxShadow(color: Palette.lantern.withValues(alpha: 0.5), blurRadius: 12)],
            ),
            child: past
                ? const Icon(Icons.check_rounded, size: 18, color: Palette.paper)
                : SizedBox.square(
                    dimension: lit ? 26 : 20,
                    child: FittedBox(child: CurrencyIcon(main.key)),
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            past ? '$day' : '+${main.value}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: lit ? FontWeight.w800 : FontWeight.w600,
              color: Palette.ink.withValues(alpha: lit ? 0.9 : 0.6),
            ),
          ),
        ],
      ),
    );
  }
}
