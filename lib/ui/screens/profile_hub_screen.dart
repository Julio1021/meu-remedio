import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'backup_screen.dart';
import 'prn_screen.dart';
import 'privacy_screen.dart';
import 'profiles_screen.dart';
import 'reliability_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'stock_detail_screen.dart';
import 'water_screen.dart';

/// Aba "Mais": perfil, garantia dos lembretes e demais áreas do app.
class ProfileHubScreen extends StatelessWidget {
  const ProfileHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final p = app.activeProfile!;
    final r = app.reliability;
    final problems = r?.problems ?? 0;
    void go(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(0, 0, 0, 40), children: [
          const PageTitle('Mais'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Panel(
                onTap: () => go(const ProfilesScreen()),
                child: Row(children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: Color(p.color),
                    child: Text(p.name.characters.first.toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 22)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.name, style: context.tt.titleLarge),
                      Text('${p.relation} • ${app.meds.length} ${app.meds.length == 1 ? 'remédio' : 'remédios'}', style: context.tt.bodySmall),
                    ]),
                  ),
                  Text(app.profiles.length > 1 ? 'Trocar' : 'Perfis', style: context.tt.labelLarge?.copyWith(color: context.cs.primary)),
                  Icon(Icons.chevron_right_rounded, color: context.cs.primary),
                ]),
              ),
              const SizedBox(height: 12),
              Panel(
                color: problems > 0 ? AppColors.coral.withValues(alpha: context.isDark ? 0.18 : 0.08) : AppColors.success.withValues(alpha: context.isDark ? 0.16 : 0.07),
                borderColor: (problems > 0 ? AppColors.coral : AppColors.success).withValues(alpha: 0.4),
                onTap: () => go(const ReliabilityScreen()),
                child: Row(children: [
                  Icon(problems > 0 ? Icons.gpp_maybe_rounded : Icons.verified_user_rounded,
                      color: problems > 0 ? AppColors.coral : AppColors.success, size: 34),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Garantia dos lembretes', style: context.tt.titleMedium),
                      Text(problems > 0 ? (problems == 1 ? '1 ajuste para o alarme nunca falhar' : '$problems ajustes para o alarme nunca falhar') : 'Tudo pronto para os alarmes tocarem',
                          style: context.tt.bodySmall),
                    ]),
                  ),
                  Icon(Icons.chevron_right_rounded, color: context.tones.ink3),
                ]),
              ),
              SettingsGroup(title: 'Acompanhamento', children: [
                SettingsTile(
                    icon: Icons.water_drop_rounded,
                    color: const Color(0xFF1D8FD1),
                    title: 'Água',
                    subtitle: 'Meta diária, sequência e lembretes',
                    onTap: () => go(const WaterScreen())),
                SettingsTile(
                    icon: Icons.bar_chart_rounded,
                    color: AppColors.info,
                    title: 'Relatórios',
                    subtitle: 'Adesão, evolução e PDF para o médico',
                    onTap: () => go(const ReportsScreen())),
                SettingsTile(
                    icon: Icons.inventory_2_rounded,
                    color: AppColors.pending,
                    title: 'Estoque',
                    subtitle: 'Quanto resta e quando comprar',
                    onTap: () => go(const StockScreen())),
                SettingsTile(
                    icon: Icons.back_hand_rounded,
                    color: const Color(0xFF7C5CD6),
                    title: 'Uso eventual',
                    subtitle: 'Remédios só quando necessário',
                    onTap: () => go(const PrnScreen())),
              ]),
              SettingsGroup(title: 'Família e compartilhamento', children: [
                SettingsTile(
                    icon: Icons.people_alt_rounded,
                    title: 'Perfis',
                    subtitle: 'Cada pessoa com seus remédios e alarmes',
                    onTap: () => go(const ProfilesScreen())),
                SettingsTile(
                    icon: Icons.ios_share_rounded,
                    title: 'Compartilhar lista de remédios',
                    subtitle: 'PDF para familiares ou profissionais',
                    onTap: () => go(const SharingScreen())),
              ]),
              SettingsGroup(title: 'App', children: [
                SettingsTile(
                    icon: Icons.tune_rounded,
                    color: const Color(0xFF4F5F66),
                    title: 'Ajustes',
                    subtitle: 'Aparência, texto e horários',
                    onTap: () => go(const SettingsScreen())),
                SettingsTile(
                    icon: Icons.shield_outlined,
                    color: const Color(0xFF4F5F66),
                    title: 'Privacidade',
                    subtitle: 'Modo discreto e exclusão de dados',
                    onTap: () => go(const PrivacyScreen())),
                SettingsTile(
                    icon: Icons.backup_outlined,
                    color: const Color(0xFF4F5F66),
                    title: 'Backup',
                    subtitle: 'Salvar e restaurar seus dados',
                    onTap: () => go(const BackupScreen())),
              ]),
              const SizedBox(height: 24),
              Text('Meu Remédio • Não substitui a orientação de um profissional de saúde.',
                  textAlign: TextAlign.center, style: context.tt.bodySmall),
            ]),
          ),
        ]),
      ),
    );
  }
}
