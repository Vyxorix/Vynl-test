import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';

/// Supported explicit locale options (with `system` following device locale).
enum VynlLocalePreference {
  system('system', 'System default'),
  en('en', 'English'),
  ar('ar', 'العربية (RTL)');

  const VynlLocalePreference(this.code, this.label);

  final String code;
  final String label;

  Locale? get locale => switch (this) {
        VynlLocalePreference.system => null,
        VynlLocalePreference.en => const Locale('en'),
        VynlLocalePreference.ar => const Locale('ar'),
      };

  static VynlLocalePreference fromCode(String? raw) {
    return VynlLocalePreference.values.firstWhere(
      (value) => value.code == raw,
      orElse: () => VynlLocalePreference.system,
    );
  }
}

final localeControllerProvider =
    NotifierProvider<LocaleController, VynlLocalePreference>(
  LocaleController.new,
);

/// Persists Vynl's optional explicit app locale override.
class LocaleController extends Notifier<VynlLocalePreference> {
  @override
  VynlLocalePreference build() {
    final raw = ref.watch(localKeyValueStoreProvider).getString(
          StorageKeys.localeCode,
        );
    return VynlLocalePreference.fromCode(raw);
  }

  Future<void> setPreference(VynlLocalePreference next) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setString(StorageKeys.localeCode, next.code);
    if (ref.mounted) {
      state = next;
    }
  }
}

/// Lightweight, dependency-free localization table supporting LTR and RTL.
@immutable
class VynlLocalizations {
  const VynlLocalizations(this.locale);

  final Locale locale;

  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ar'),
  ];

  static const LocalizationsDelegate<VynlLocalizations> delegate =
      _VynlLocalizationsDelegate();

  static VynlLocalizations of(BuildContext context) {
    return Localizations.of<VynlLocalizations>(context, VynlLocalizations) ??
        const VynlLocalizations(Locale('en'));
  }

  bool get isRtl => locale.languageCode == 'ar';

  static const Map<String, Map<String, String>> _strings =
      <String, Map<String, String>>{
    'en': <String, String>{
      'settings': 'Settings',
      'search_settings': 'Search settings',
      'no_matching_settings': 'No matching settings',
      'appearance': 'Appearance',
      'language': 'Language & layout',
      'playback': 'Playback',
      'library': 'Library',
      'network_sources': 'Sources & network',
      'storage': 'Storage & offline',
      'backup': 'Data & backup',
      'security': 'Security',
      'privacy': 'Privacy & permissions',
      'about': 'About & licenses',
      'unlock_vynl': 'Unlock Vynl',
      'enter_pin': 'Enter PIN',
      'wrong_pin': 'Incorrect PIN. Try again.',
    },
    'ar': <String, String>{
      'settings': 'الإعدادات',
      'search_settings': 'البحث في الإعدادات',
      'no_matching_settings': 'لا توجد إعدادات مطابقة',
      'appearance': 'المظهر',
      'language': 'اللغة والتخطيط',
      'playback': 'التشغيل',
      'library': 'المكتبة',
      'network_sources': 'المصادر والشبكة',
      'storage': 'التخزين وعدم الاتصال',
      'backup': 'البيانات والنسخ الاحتياطي',
      'security': 'الأمان',
      'privacy': 'الخصوصية والأذونات',
      'about': 'حول التطبيق والتراخيص',
      'unlock_vynl': 'فتح Vynl',
      'enter_pin': 'أدخل رمز PIN',
      'wrong_pin': 'رمز PIN غير صحيح. حاول مرة أخرى.',
    },
  };

  String text(String key) {
    final table = _strings[locale.languageCode] ?? _strings['en']!;
    return table[key] ?? _strings['en']![key] ?? key;
  }
}

final class _VynlLocalizationsDelegate
    extends LocalizationsDelegate<VynlLocalizations> {
  const _VynlLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return VynlLocalizations.supportedLocales
        .any((item) => item.languageCode == locale.languageCode);
  }

  @override
  Future<VynlLocalizations> load(Locale locale) async {
    return VynlLocalizations(locale);
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<VynlLocalizations> old) {
    return false;
  }
}
