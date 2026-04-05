import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../constants/app_constants.dart';
import '../providers/app_settings_provider.dart';
import '../utils/app_translations.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _showAppInfoDialog(BuildContext context) async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (!context.mounted) {
      return;
    }

    showAboutDialog(
      context: context,
      applicationName: appName,
      applicationVersion:
          '${AppTranslations.text(context, 'about.version')} ${packageInfo.version} (${packageInfo.buildNumber})',
      applicationIcon: _buildBrandIcon(context),
      children: [
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            AppTranslations.text(context, 'about.description'),
            textAlign: TextAlign.left,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '${AppTranslations.text(context, 'about.author')}: HEIHAL',
          ),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            AppTranslations.text(context, 'info.attributionTitle'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _creditChip(
              label: AppTranslations.text(context, 'source.osm'),
              color: const Color(0xFF2563EB),
            ),
            _creditChip(
              label: AppTranslations.text(context, 'source.afir'),
              color: const Color(0xFF0F766E),
            ),
            _creditChip(
              label: AppTranslations.text(context, 'source.ocm'),
              color: const Color(0xFF7C3AED),
            ),
            _creditChip(
              label: AppTranslations.text(context, 'source.mcn'),
              color: const Color(0xFF9A3412),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            AppTranslations.text(context, 'info.attributionBody'),
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(AppTranslations.text(context, 'settings.title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: AppTranslations.text(context, 'settings.appInfo'),
            onPressed: () => _showAppInfoDialog(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            AppTranslations.text(context, 'settings.themeMode'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<ThemeMode>(
            initialValue: settings.themeMode,
            items: [
              DropdownMenuItem(
                value: ThemeMode.system,
                child: Text(AppTranslations.text(context, 'settings.system')),
              ),
              DropdownMenuItem(
                value: ThemeMode.light,
                child: Text(AppTranslations.text(context, 'settings.light')),
              ),
              DropdownMenuItem(
                value: ThemeMode.dark,
                child: Text(AppTranslations.text(context, 'settings.dark')),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                settings.setThemeMode(value);
              }
            },
          ),
          const SizedBox(height: 20),
          Text(
            AppTranslations.text(context, 'settings.language'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: settings.languageCode,
            items: [
              DropdownMenuItem(
                value: 'system',
                child: Text(AppTranslations.text(context, 'settings.system')),
              ),
              DropdownMenuItem(
                value: 'fi',
                child: Text(AppTranslations.text(context, 'settings.finnish')),
              ),
              DropdownMenuItem(
                value: 'en',
                child: Text(AppTranslations.text(context, 'settings.english')),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                settings.setLanguageCode(value);
              }
            },
          ),
          const SizedBox(height: 20),
          Text(
            AppTranslations.text(context, 'settings.mapTheme'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: settings.mapTheme,
            items: [
              DropdownMenuItem(
                value: 'standard',
                child: Text(AppTranslations.text(context, 'settings.standard')),
              ),
              DropdownMenuItem(
                value: 'light',
                child: Text(AppTranslations.text(context, 'settings.light')),
              ),
              DropdownMenuItem(
                value: 'dark',
                child: Text(AppTranslations.text(context, 'settings.dark')),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                settings.setMapTheme(value);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBrandIcon(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF14B8A6), Color(0xFF34D399)]
              : const [Color(0xFF0D9488), Color(0xFF22C55E)],
        ),
        border: Border.all(
          color: isDark ? const Color(0x66FFFFFF) : const Color(0x22000000),
          width: 1,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: const [
          Icon(Icons.location_on, color: Colors.white, size: 28),
          Positioned(
            bottom: 8,
            child: Icon(Icons.bolt, color: Color(0xFFFFD54F), size: 14),
          ),
        ],
      ),
    );
  }

  Widget _creditChip({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
