import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../services/system_bridge.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/landscape.dart';
import 'reliability_screen.dart';

/// Primeiro uso: boas-vindas, nome e preparação do aparelho para os alarmes.
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> with WidgetsBindingObserver {
  final _pc = PageController();
  int _page = 0;
  final _name = TextEditingController();
  bool _demo = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final app = context.read<AppState>();
    if (app.activeProfile != null) _name.text = app.activeProfile!.name;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pc.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _page == 2) context.read<AppState>().checkReliability();
  }

  void _go(int p) {
    FocusScope.of(context).unfocus();
    if (context.read<AppState>().settings.reduceMotion) {
      _pc.jumpToPage(p);
    } else {
      _pc.animateToPage(p, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  Future<void> _saveProfile() async {
    final n = _name.text.trim();
    if (n.isEmpty) {
      showSnack(context, 'Escreva como podemos chamar você.');
      return;
    }
    setState(() => _saving = true);
    final app = context.read<AppState>();
    if (app.activeProfile == null) {
      final p = await app.addProfile(Profile(name: n, relation: 'Eu'));
      await app.switchProfile(p);
    } else {
      await app.updateProfile(app.activeProfile!.copyWith(name: n));
    }
    if (_demo && !app.settings.demoData) {
      final mine = app.activeProfile!;
      await app.loadDemo();
      await app.switchProfile(mine);
    }
    if (!mounted) return;
    setState(() => _saving = false);
    await app.checkReliability();
    _go(2);
  }

  /// Pede tudo em sequência: notificações, alarmes exatos e bateria.
  Future<void> _allowAll() async {
    final app = context.read<AppState>();
    await app.requestPermissions();
    final r = await app.checkReliability();
    if (r != null && !r.batteryUnrestricted) await SystemBridge.requestIgnoreBatteryOptimizations();
  }

  Future<void> _finish() async {
    final app = context.read<AppState>();
    if (!(app.reliability?.notifications ?? false)) {
      try {
        await app.requestPermissions();
      } catch (_) {}
    }
    await app.updateSettings(app.settings.copyWith(onboardingDone: true), reschedule: true);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
            child: Row(children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i <= _page ? context.cs.primary : context.tones.line,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: PageView(
              controller: _pc,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (p) => setState(() => _page = p),
              children: [
                _welcome(context),
                _profile(context),
                ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), children: [
                  Text('Para o alarme\nnunca falhar', style: context.tt.headlineLarge),
                  const SizedBox(height: 10),
                  Text(
                    'O Android economiza bateria bloqueando avisos. Libere os itens abaixo e o lembrete toca no horário certo, '
                    'mesmo com o app fechado e a tela bloqueada.',
                    style: context.tt.bodyLarge?.copyWith(color: context.tones.ink2),
                  ),
                  const SizedBox(height: 20),
                  ReliabilityChecklist(report: app.reliability),
                  const SizedBox(height: 16),
                  if (!(app.reliability?.allGood ?? false))
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
                      onPressed: _allowAll,
                      icon: const Icon(Icons.lock_open_rounded),
                      label: const Text('Permitir tudo'),
                    ),
                ]),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(children: [
              if (_page > 0)
                TextButton(onPressed: () => _go(_page - 1), child: const Text('Voltar'))
              else
                const SizedBox(),
              const Spacer(),
              SizedBox(
                width: 190,
                child: FilledButton(
                  onPressed: _saving
                      ? null
                      : () {
                          if (_page == 0) {
                            _go(1);
                          } else if (_page == 1) {
                            _saveProfile();
                          } else {
                            _finish();
                          }
                        },
                  child: Text(_page == 2 ? 'Começar' : 'Continuar'),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _welcome(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(24, 32, 24, 24), children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: LivingLandscape(
            height: 230,
            groundColor: Theme.of(context).scaffoldBackgroundColor,
            animate: !context.read<AppState>().settings.reduceMotion,
            flowers: const [
              FlowerSpec('a', 0xFFE2553F, FlowerState.bloom),
              FlowerSpec('b', 0xFF7C5CD6, FlowerState.bloom),
              FlowerSpec('c', 0xFFE09A00, FlowerState.bloom),
              FlowerSpec('d', 0xFF3B78E7, FlowerState.bud),
              FlowerSpec('e', 0xFFD9488B, FlowerState.bud),
            ],
          ),
        ),
        const SizedBox(height: 28),
        Text('Cada dose,\nno horário certo.', style: context.tt.headlineLarge?.copyWith(fontSize: 34)),
        const SizedBox(height: 12),
        Text('Um alarme de remédios simples, que funciona sem internet. A cada dose tomada, uma flor se abre no seu jardim.',
            style: context.tt.bodyLarge?.copyWith(color: context.tones.ink2)),
        const SizedBox(height: 28),
        const _Feature(Icons.alarm_rounded, 'Alarme de verdade', 'Toca mesmo no silencioso e aparece na tela bloqueada.'),
        const _Feature(Icons.touch_app_rounded, 'Um toque para registrar', 'Responda "Tomei" direto no aviso, sem abrir o app.'),
        const _Feature(Icons.insights_rounded, 'Histórico e estoque', 'Veja o que foi tomado e saiba quando comprar mais.'),
      ]);

  Widget _profile(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), children: [
        Text('Como podemos\nchamar você?', style: context.tt.headlineLarge),
        const SizedBox(height: 10),
        Text('Depois você pode adicionar familiares, cada um com seus remédios e alarmes.',
            style: context.tt.bodyLarge?.copyWith(color: context.tones.ink2)),
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _saveProfile(),
          style: context.tt.titleMedium,
          decoration: const InputDecoration(labelText: 'Seu nome', prefixIcon: Icon(Icons.person_rounded)),
        ),
        const SizedBox(height: 16),
        SettingsGroup(children: [
          SwitchTile(
            icon: Icons.science_outlined,
            color: const Color(0xFF7C5CD6),
            title: 'Incluir dados de exemplo',
            subtitle: 'Num perfil separado, para conhecer o app',
            value: _demo,
            onChanged: (v) => setState(() => _demo = v),
          ),
        ]),
      ]);
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const _Feature(this.icon, this.title, this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: context.tones.primarySoft, borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, color: context.cs.primary, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.tt.titleMedium),
              const SizedBox(height: 2),
              Text(text, style: context.tt.bodyMedium?.copyWith(color: context.tones.ink2)),
            ]),
          ),
        ]),
      );
}
