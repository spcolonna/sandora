import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sandora/garden/economy.dart';
import 'package:sandora/garden/progress.dart';
import 'package:sandora/minigames/common/minigame_screen.dart';
import 'package:sandora/minigames/common/result_panel.dart';
import 'package:sandora/settings.dart';
import 'package:sandora/ui/theme/palette.dart';
import 'package:sandora/ui/widgets/currency.dart';

import 'helpers.dart';

void main() {
  testWidgets('tocar el resultado adelanta: todo a la vista y las cifras en su valor final', (tester) async {
    tester.view.physicalSize = const Size(1320, 2868);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load(const ['es']);
    await Progress.instance.load(loadBalance());
    await tester.pumpWidget(
      MaterialApp(
        theme: Palette.theme(),
        home: Scaffold(
          body: Stack(
            children: [
              ResultPanel(
                id: 'sand',
                outcome: const RunOutcome(score: 800, stars: 2, headline: 'Círculo', detail: 'Precisión 80%'),
                reward: const Reward(37, Essence.sand, 4, calm: 30),
                calmBefore: 0,
                onAgain: () {},
                onGarden: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1000));
    // Todavía contando: las Piedritas no llegaron a 37.
    expect(find.text('+37'), findsNothing);
    await tester.tap(find.text('Círculo'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('+37'), findsOneWidget);
    expect(find.text('+4'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('la billetera del Mercado muestra lo gastado con un −N que se va', (tester) async {
    Widget at(int v) => MaterialApp(
      home: Scaffold(body: Center(child: WalletChip('pebbles', v))),
    );
    await tester.pumpWidget(at(120));
    expect(find.textContaining('−'), findsNothing);
    await tester.pumpWidget(at(90));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('−30'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('−30'), findsNothing);
  });
}
