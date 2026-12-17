import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/formatters.dart';

/// Lê "HH:MM" digitado (com ou sem os dois-pontos). Aceita "8", "830",
/// "0830", "8:30" e "08:30". Devolve null se não for um horário válido.
TimeOfDay? parseTypedTime(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  int h, m;
  if (t.contains(':')) {
    final parts = t.split(':');
    if (parts.length != 2) return null;
    final hh = int.tryParse(parts[0]);
    final mm = parts[1].isEmpty ? 0 : int.tryParse(parts[1]);
    if (hh == null || mm == null || parts[1].length > 2) return null;
    h = hh;
    m = mm;
  } else {
    if (!RegExp(r'^\d{1,4}$').hasMatch(t)) return null;
    if (t.length <= 2) {
      h = int.parse(t);
      m = 0;
    } else {
      h = int.parse(t.substring(0, t.length - 2));
      m = int.parse(t.substring(t.length - 2));
    }
  }
  if (h < 0 || h > 23 || m < 0 || m > 59) return null;
  return TimeOfDay(hour: h, minute: m);
}

/// Mantém só números e coloca os dois-pontos sozinho antes dos minutos.
class _TimeMask extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 4) digits = digits.substring(0, 4);
    // Os dois últimos números são os minutos: "830" vira 8:30 e "2145", 21:45.
    final text = digits.length <= 2 ? digits : '${digits.substring(0, digits.length - 2)}:${digits.substring(digits.length - 2)}';
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Pede um horário digitado direto no campo, sem o relógio redondo.
/// O teclado numérico já abre; basta digitar os quatro números.
Future<TimeOfDay?> askTime(BuildContext context, {required TimeOfDay initial, String title = 'Horário'}) {
  return showDialog<TimeOfDay>(
    context: context,
    builder: (_) => _TimeDialog(initial: initial, title: title),
  );
}

class _TimeDialog extends StatefulWidget {
  final TimeOfDay initial;
  final String title;
  const _TimeDialog({required this.initial, required this.title});

  @override
  State<_TimeDialog> createState() => _TimeDialogState();
}

class _TimeDialogState extends State<_TimeDialog> {
  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final text = hm(widget.initial.hour, widget.initial.minute);
    // Tudo selecionado: o primeiro número digitado já substitui o horário.
    _ctrl = TextEditingController(text: text)..selection = TextSelection(baseOffset: 0, extentOffset: text.length);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final t = parseTypedTime(_ctrl.text);
    if (t == null) {
      setState(() => _error = 'Horário inválido. Use de 00:00 a 23:59.');
      return;
    }
    Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          key: const Key('campo-hora'),
          controller: _ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [_TimeMask()],
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: 2, fontFeatures: [FontFeature.tabularFigures()]),
          decoration: InputDecoration(
            hintText: 'hh:mm',
            errorText: _error,
            errorMaxLines: 2,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 8),
        Text('Digite só os números: 830 vira 8:30, 2145 vira 21:45.',
            textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _submit, child: const Text('OK')),
      ],
    );
  }
}
