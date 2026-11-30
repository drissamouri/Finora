import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'forms.dart';
import 'localization.dart';

const _languageKey = 'finora.language.v1';

final languageStorageProvider = Provider((ref) => const FlutterSecureStorage());

final languageProvider = AsyncNotifierProvider<FinoraLanguage, Locale>(
  FinoraLanguage.new,
);

class FinoraLanguage extends AsyncNotifier<Locale> {
  bool _saving = false;

  @override
  Future<Locale> build() async {
    final storage = ref.watch(languageStorageProvider);
    try {
      final language = await storage.read(key: _languageKey);
      return finoraLocales.firstWhere(
        (locale) => locale.languageCode == language,
        orElse: () => finoraLocales.first,
      );
    } on Exception {
      return finoraLocales.first;
    }
  }

  Future<void> select(String code) async {
    final locale = finoraLocales.firstWhere(
      (item) => item.languageCode == code,
    );
    if (state.value == locale || state.isLoading || _saving) return;
    _saving = true;
    try {
      await ref
          .read(languageStorageProvider)
          .write(key: _languageKey, value: code);
      if (ref.mounted) state = AsyncData(locale);
    } finally {
      _saving = false;
    }
  }
}

class LanguageField extends ConsumerWidget {
  const LanguageField({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(languageProvider);
    return ChoiceField<String>(
      label: context.tr('Language', 'اللغة'),
      value: language.value?.languageCode ?? finoraLocales.first.languageCode,
      options: const {'en': 'English', 'ar': 'العربية'},
      onChanged: language.isLoading
          ? null
          : (code) async {
              if (code == null) return;
              try {
                await ref.read(languageProvider.notifier).select(code);
              } on Exception {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      context.tr(
                        'Could not save the language. Try again.',
                        'تعذر حفظ اللغة. حاول مجددًا.',
                      ),
                    ),
                  ),
                );
              }
            },
    );
  }
}
