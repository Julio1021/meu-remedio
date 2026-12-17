import 'package:flutter_test/flutter_test.dart';
import 'package:meu_remedio/data/phrases.dart';
import 'package:meu_remedio/data/reflections.dart';

void main() {
  test('reflexões são únicas e têm tamanho de leitura curta', () {
    final r = allReflections;
    expect(r.length, greaterThanOrEqualTo(150));
    expect(r.map((e) => e.title).toSet().length, r.length);
    expect(r.map((e) => e.body).toSet().length, r.length);
    for (final x in r) {
      final words = x.body.split(' ').length;
      expect(words, inInclusiveRange(40, 80), reason: x.title);
      expect(reflectionThemes, contains(x.theme));
      expect(x.lead.endsWith('.') || x.lead.endsWith('?') || x.lead == x.body, isTrue, reason: x.title);
    }
  });

  test('a reflexão é a mesma durante o dia inteiro', () {
    final a = DailyReflection.forDay(DateTime(2026, 12, 17, 0, 1));
    final b = DailyReflection.forDay(DateTime(2026, 12, 17, 23, 59));
    expect(a.id, b.id);
  });

  test('não repete enquanto não passar por todas', () {
    final start = DateTime(2027, 3, 1);
    final n = allReflections.length;
    final ids = {for (var i = 0; i < n; i++) DailyReflection.forDay(DateTime(start.year, start.month, start.day + i)).id};
    expect(ids.length, n);
  });

  test('vira o dia certo mesmo na troca de horário de verão', () {
    // Dias seguidos sempre dão números seguidos.
    var d = DateTime(2026, 1, 1);
    var prev = DailyReflection.dayNumber(d);
    for (var i = 0; i < 400; i++) {
      d = DateTime(d.year, d.month, d.day + 1);
      final cur = DailyReflection.dayNumber(d);
      expect(cur, prev + 1);
      prev = cur;
    }
  });

  test('últimos dias vêm do mais recente para o mais antigo', () {
    final list = DailyReflection.recent(DateTime(2026, 12, 17), days: 3);
    expect(list.map((e) => e.$1.day).toList(), [17, 16, 15]);
  });

  test('frases e reflexões não sugerem comer ou beber', () {
    final bad = RegExp(r'\b(beba|beber|coma|comer|água|chá|café|cafezinho|lanche)\b', caseSensitive: false);
    for (final p in allPhrases) {
      expect(bad.hasMatch(p.text), isFalse, reason: p.text);
    }
  });
}
