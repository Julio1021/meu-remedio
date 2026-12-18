import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_remedio/data/settings.dart';
import 'package:meu_remedio/services/notification_service.dart';
import 'package:meu_remedio/ui/widgets/time_input.dart';

void main() {
  group('Canal dos lembretes', () {
    test('padrão volta ao canal que funcionava (som do aparelho, alarme)', () {
      const s = AppSettings();
      expect(s.customSound, isFalse);
      expect(NotificationService.instance.doseChannelId(s), 'dose_alarme_v2');
    });

    test('valor salvo pela build 122 é ignorado: som próprio fica desligado', () {
      final s = AppSettings.fromKv({'customSound': 'true'});
      expect(s.customSound, isFalse);
      expect(NotificationService.instance.doseChannelId(s), 'dose_alarme_v2');
    });

    test('som próprio gravado ligado volta para as categorias de sempre', () {
      final s = AppSettings.fromKv(const AppSettings(customSound: true).toKv());
      expect(s.customSound, isFalse);
      expect(NotificationService.instance.doseChannelId(s), 'dose_alarme_v2');
    });

    test('sem vibração e volume de notificação mantêm os canais antigos', () {
      expect(NotificationService.instance.doseChannelId(const AppSettings(vibration: false)), 'dose_alarme_sem_vibrar_v2');
      expect(NotificationService.instance.doseChannelId(const AppSettings(alarmSound: false)), 'dose_normal_v2');
    });
  });

  group('Motor nativo de lembretes', () {
    test('lembrete nativo carrega canal, ações e tela cheia da dose', () {
      final at = DateTime(2026, 12, 18, 8, 30);
      final entry = NotificationService.instance.buildNativeEntry(
        42,
        at,
        'Hora do remédio',
        'Dipirona — 1 comprimido',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'dose_alarme_v2',
            'Doses (alarme)',
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            fullScreenIntent: true,
            ongoing: true,
            autoCancel: false,
            timeoutAfter: 600000,
            actions: [
              AndroidNotificationAction('taken', 'TOMEI', cancelNotification: true),
              AndroidNotificationAction('snooze', 'EM 10 MIN', cancelNotification: true),
            ],
          ),
        ),
        payload: '{"t":"dose"}',
      );
      expect(entry['id'], 42);
      expect(entry['at'], at.millisecondsSinceEpoch);
      expect(entry['wall'], [2026, 12, 18, 8, 30, 0]);
      expect(entry['channelId'], 'dose_alarme_v2');
      expect(entry['category'], 'alarm');
      expect(entry['audioUsage'], 4); // USAGE_ALARM
      expect(entry['fullScreen'], isTrue);
      expect(entry['ongoing'], isTrue);
      expect(entry['autoCancel'], isFalse);
      expect(entry['timeoutMs'], 600000);
      expect(entry['alarmClock'], isTrue);
      expect(entry['playSound'], isTrue);
      expect(entry['vibrationPattern'], isNotNull);
      final actions = entry['actions'] as List;
      expect(actions.length, 2);
      expect((actions.first as Map)['id'], 'taken');
    });

    test('remédio discreto continua sem som nem vibração no nativo', () {
      final entry = NotificationService.instance.buildNativeEntry(
        7,
        DateTime(2026, 12, 18, 9),
        'Lembrete',
        'Você tem um lembrete.',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'dose_discreto_v2',
            'Doses (discretas)',
            importance: Importance.high,
            playSound: true,
            enableVibration: true,
          ),
        ),
      );
      expect(entry['playSound'], isFalse);
      expect(entry['vibration'], isFalse);
      expect(entry['vibrationPattern'], isNull);
    });

    test('reserva só para doses das próximas 48 h', () {
      final now = DateTime(2026, 12, 18, 8);
      expect(NotificationService.backupWanted(now.add(const Duration(minutes: 1)), now), isTrue);
      expect(NotificationService.backupWanted(now.add(const Duration(hours: 48)), now), isTrue);
      expect(NotificationService.backupWanted(now.add(const Duration(hours: 49)), now), isFalse);
      expect(NotificationService.backupWanted(now.subtract(const Duration(minutes: 1)), now), isFalse);
    });
  });

  group('Hora digitada', () {
    test('aceita formatos comuns', () {
      expect(parseTypedTime('0830'), const TimeOfDay(hour: 8, minute: 30));
      expect(parseTypedTime('08:30'), const TimeOfDay(hour: 8, minute: 30));
      expect(parseTypedTime('830'), const TimeOfDay(hour: 8, minute: 30));
      expect(parseTypedTime('8'), const TimeOfDay(hour: 8, minute: 0));
      expect(parseTypedTime('23:59'), const TimeOfDay(hour: 23, minute: 59));
      expect(parseTypedTime('00:00'), const TimeOfDay(hour: 0, minute: 0));
    });

    test('recusa horários inválidos', () {
      for (final t in ['', '24:00', '12:60', '2400', 'ab', '1:2:3', '12:345']) {
        expect(parseTypedTime(t), isNull, reason: t);
      }
    });

    testWidgets('digitar 2145 e OK devolve 21:45', (tester) async {
      TimeOfDay? got;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(
            onPressed: () async => got = await askTime(c, initial: const TimeOfDay(hour: 8, minute: 0)),
            child: const Text('abrir'),
          ))));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-hora')), '830');
      await tester.pump();
      expect(find.text('8:30'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('campo-hora')), '2145');
      await tester.pump();
      expect(find.text('21:45'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(got, const TimeOfDay(hour: 21, minute: 45));
    });

    testWidgets('hora inválida mostra erro e não fecha', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(
            onPressed: () => askTime(c, initial: const TimeOfDay(hour: 8, minute: 0)),
            child: const Text('abrir'),
          ))));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-hora')), '2561');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Horário inválido. Use de 00:00 a 23:59.'), findsOneWidget);
    });
  });
}
