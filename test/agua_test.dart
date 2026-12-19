import 'package:flutter_test/flutter_test.dart';
import 'package:meu_remedio/services/water_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('formata mililitros', () {
    expect(fmtMl(250), '250 ml');
    expect(fmtMl(2000), '2.000 ml');
    expect(fmtMl(2000, short: true), '2 L');
    expect(fmtMl(1500, short: true), '1,5 L');
  });

  test('sequência, recorde e níveis', () async {
    final n = DateTime.now();
    DateTime d(int back) => DateTime(n.year, n.month, n.day - back, 9);
    final store = WaterStore.instance;
    store.useMemory(settings: const WaterSettings(goalMl: 2000), days: {
      for (final b in [1, 2, 3]) waterDayKey(d(b)): [WaterSip(d(b), 2000)],
      waterDayKey(d(4)): [WaterSip(d(4), 900)],
      for (final b in [5, 6, 7, 8, 9]) waterDayKey(d(b)): [WaterSip(d(b), 2100)],
    });
    expect(store.streakBefore(n), 3);
    expect(store.streak, 3);
    expect(store.bestStreak, 5);
    expect(store.goalDays, 8);
    expect(WaterLevel.of(store.goalDays).name, 'Riacho');

    var reached = false;
    final sub = store.goalReached.stream.listen((_) => reached = true);
    await store.addSip(1500);
    expect(reached, isFalse);
    await store.addSip(600);
    await Future<void>.delayed(Duration.zero);
    expect(reached, isTrue);
    expect(store.streak, 4);
    await store.undoLast();
    expect(store.todayTotal, 1500);
    await sub.cancel();
  });

  test('ajustes inválidos ficam dentro dos limites', () {
    final s = WaterSettings.fromJson({'goal': 99999, 'interval': 1, 'cup': -5});
    expect(s.goalMl, 6000);
    expect(s.intervalMin, 15);
    expect(s.cupMl, 50);
  });
}
