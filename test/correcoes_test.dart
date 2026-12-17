import 'package:flutter_test/flutter_test.dart';
import 'package:meu_remedio/data/models.dart';
import 'package:meu_remedio/domain/analytics.dart';
import 'package:meu_remedio/domain/schedule_engine.dart';
import 'package:meu_remedio/ui/widgets/common.dart';

DoseView _d(DateTime at, DoseStatus st) =>
    DoseView(med: const Medication(id: 1, profileId: 1, name: 'X'), scheduledAt: at, record: null, status: st);

void main() {
  group('Tomei em outro horário', () {
    test('dose das 23:00 tomada à 00:30 fica no dia seguinte', () {
      final ref = DateTime(2026, 12, 16, 23);
      final now = DateTime(2026, 12, 17, 0, 40);
      expect(pastTimeNear(ref, 0, 30, now: now), DateTime(2026, 12, 17, 0, 30));
    });

    test('dose das 08:00 tomada às 07:50 fica no mesmo dia', () {
      final ref = DateTime(2026, 12, 17, 8);
      final now = DateTime(2026, 12, 17, 9);
      expect(pastTimeNear(ref, 7, 50, now: now), DateTime(2026, 12, 17, 7, 50));
    });

    test('horário no futuro não é aceito', () {
      final ref = DateTime(2026, 12, 17, 8);
      final now = DateTime(2026, 12, 17, 9);
      // 10:00 de hoje ainda não chegou; ontem às 10:00 fica a 22 h da dose.
      expect(pastTimeNear(ref, 10, 0, now: now), DateTime(2026, 12, 16, 10));
    });
  });

  test('calendário: hoje com doses ainda por vir não aparece com pendências', () {
    final now = DateTime(2026, 12, 17, 10);
    final day = DateTime(2026, 12, 17);
    expect(markForDay([_d(DateTime(2026, 12, 17, 8), DoseStatus.taken), _d(DateTime(2026, 12, 17, 20), DoseStatus.pending)], day, now),
        DayMark.future);
    expect(markForDay([_d(DateTime(2026, 12, 17, 8), DoseStatus.late)], day, now), DayMark.partial);
  });
}
