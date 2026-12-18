/// Plugin local do motor nativo de lembretes (só Android).
///
/// O lado Dart vive no app (`lib/services/native_alarms.dart`), falando com
/// o canal `meu_remedio/alarmes`. Este pacote existe para o Flutter
/// registrar o `AlarmsPlugin` automaticamente em todos os engines —
/// inclusive no isolate de fundo que trata TOMEI/ADIAR com o app fechado.
library;
