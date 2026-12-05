import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/language_field.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../core/money.dart';

import 'app_lock_ui.dart';
import 'currency_rates.dart';
import 'data_portability.dart';
import 'legal_documents.dart';

Map<String, String> themeOptions(BuildContext context) => {
  'dark': context.tr('Dark', 'داكن'),
  'light': context.tr('Light', 'فاتح'),
  'system': context.tr('Follow device', 'حسب إعدادات الجهاز'),
};
Map<String, String> accentOptions(BuildContext context) => {
  'lavender': context.tr('Lavender', 'خزامي'),
  'mint': context.tr('Mint', 'نعناعي'),
  'sky': context.tr('Sky blue', 'أزرق سماوي'),
};

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final account = TextEditingController();
  final balance = TextEditingController();
  String currency = 'MAD', theme = 'dark';
  bool saving = false;
  Object? error;

  @override
  void dispose() {
    account.dispose();
    balance.dispose();
    super.dispose();
  }

  Future<void> start() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (account.text.trim().isEmpty && balance.text.trim().isNotEmpty) {
        throw const FormatException(
          'Name the account for this opening balance.',
        );
      }
      final opening = balance.text.trim().isEmpty
          ? 0
          : parseMinor(balance.text, currency);
      final repository = await ref.read(repositoryProvider.future);
      await repository.initialize(
        currency,
        theme,
        account: account.text,
        opening: opening,
      );
    } catch (exception) {
      if (mounted) {
        setState(() {
          saving = false;
          error = exception;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LedgerBackdrop(
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 510),
              child: GlassPanel(
                emphasis: true,
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: BrandMark(size: 57),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      context.tr(
                        'Welcome to ${Brand.name}',
                        'مرحبًا بك في ${Brand.name}',
                      ),
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'Track what comes in, what goes out, and what you’re saving for. Finora stores your data on this device and works offline.',
                        'تابع دخلك ومصروفاتك وأهداف ادخارك. يعمل Finora بلا إنترنت ويخزن بياناتك على هذا الجهاز.',
                      ),
                    ),
                    const SizedBox(height: 22),
                    const LanguageField(),
                    const SizedBox(height: 12),
                    CurrencyField(
                      value: currency,
                      onChanged: (value) => setState(() => currency = value),
                    ),
                    const SizedBox(height: 12),
                    ChoiceField(
                      label: context.tr('Appearance', 'المظهر'),
                      value: theme,
                      options: themeOptions(context),
                      onChanged: (value) {
                        if (value != null) setState(() => theme = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: account,
                      decoration: InputDecoration(
                        labelText: context.tr(
                          'First account (optional)',
                          'الحساب الأول (اختياري)',
                        ),
                        hintText: context.tr('Checking', 'حساب جارٍ'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AmountField(
                      controller: balance,
                      currency: currency,
                      signed: true,
                      label: context.tr(
                        'Opening balance (optional)',
                        'الرصيد الافتتاحي (اختياري)',
                      ),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            context.localizeUserError(error!),
                            style: TextStyle(color: negative(context)),
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: saving ? null : start,
                      child: saving
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(context.tr('Open Finora', 'فتح Finora')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final prefs = snapshot.preferences;
    Future<void> setValue(String key, String value) async {
      try {
        final repository = await ref.read(repositoryProvider.future);
        await repository.savePreference(key, value);
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.localizeUserError(error))),
          );
        }
      }
    }

    Future<void> reset() async {
      final confirmed = await confirmAction(
        context,
        context.tr('Reset Finora?', 'هل تريد إعادة ضبط Finora؟'),
        context.tr(
          'This permanently deletes your accounts, transactions, schedules, goals, and preferences on this device. Finora will open setup again. Saved backup files and your device PIN are kept.',
          'سيؤدي ذلك إلى حذف الحسابات والمعاملات والجداول والأهداف والتفضيلات من هذا الجهاز نهائيًا. سيفتح Finora شاشة الإعداد مجددًا. تبقى النسخ الاحتياطية المحفوظة ورمز قفل التطبيق.',
        ),
        context.tr('Reset Finora', 'إعادة ضبط Finora'),
        destructive: true,
      );
      if (!confirmed || !context.mounted) return;
      final router = GoRouter.of(context);
      try {
        final repository = await ref.read(repositoryProvider.future);
        await repository.resetLedger();
        router.go('/');
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.localizeUserError(error))),
          );
        }
      }
    }

    Future<void> openLink(Uri url) async {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Could not open the link.', 'تعذّر فتح الرابط.'),
          ),
        ),
      );
    }

    return PageBody(
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('Appearance', 'المظهر'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 13),
              const LanguageField(),
              const SizedBox(height: 12),
              ChoiceField(
                label: context.tr('Theme', 'السمة'),
                value: prefs['theme'] ?? 'dark',
                options: themeOptions(context),
                onChanged: (value) {
                  if (value != null) setValue('theme', value);
                },
              ),
              const SizedBox(height: 12),
              ChoiceField(
                label: context.tr('Accent', 'لون التمييز'),
                value: prefs['accent'] ?? 'lavender',
                options: accentOptions(context),
                onChanged: (value) {
                  if (value != null) setValue('accent', value);
                },
              ),
              for (final (key, label) in [
                ('opaque', context.tr('Reduce transparency', 'تقليل الشفافية')),
                ('reducedMotion', context.tr('Reduce motion', 'تقليل الحركة')),
                ('highContrast', context.tr('High contrast', 'تباين عالٍ')),
              ])
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  value: prefs[key] == 'true',
                  onChanged: (value) => setValue(key, value.toString()),
                ),
            ],
          ),
        ),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('Data preferences', 'تفضيلات البيانات'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 13),
              CurrencyField(
                value: snapshot.currency,
                onChanged: (value) => setValue('currency', value),
              ),
              const SizedBox(height: 9),
              Text(
                context.tr(
                  'The dashboard shows accounts and activity in your selected reporting currency.',
                  'تعرض لوحة التحكم الحسابات والنشاط بعملة التقارير التي تختارها.',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.label_outline),
                label: Text(context.tr('Create category', 'إنشاء فئة')),
                onPressed: () =>
                    showEditor<bool>(context, const CategoryEditor()),
              ),
            ],
          ),
        ),
        const CurrencyRates(),
        const AppLockSettings(),
        const DataPortability(),
        GlassPanel(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.restart_alt_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(context.tr('Reset Finora', 'إعادة ضبط Finora')),
            subtitle: Text(
              context.tr(
                'Erase your Finora data and return to setup.',
                'احذف بيانات Finora وعد إلى شاشة الإعداد.',
              ),
            ),
            onTap: reset,
          ),
        ),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('Privacy & terms', 'الخصوصية والشروط'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final document in LegalDocument.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    document == LegalDocument.privacy
                        ? Icons.shield_outlined
                        : Icons.description_outlined,
                  ),
                  title: Text(document.label(context)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => document.open(context),
                ),
            ],
          ),
        ),
        GlassPanel(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.code_rounded),
            title: Text(context.tr('Made by Driss Amouri', 'صنعه إدريس عموري')),
            subtitle: const Text('github.com/drissamouri'),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => openLink(Uri.https('github.com', '/drissamouri')),
          ),
        ),
        GlassPanel(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.favorite_border_rounded),
            title: Text(context.tr('Support Finora', 'ادعم Finora')),
            subtitle: const Text('PayPal'),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => openLink(Uri.https('paypal.me', '/DRISSAMOURI')),
          ),
        ),
      ],
    );
  }
}

class CategoryEditor extends ConsumerStatefulWidget {
  const CategoryEditor({super.key});
  @override
  ConsumerState<CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends ConsumerState<CategoryEditor> {
  final name = TextEditingController();
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: context.tr('Create category', 'إنشاء فئة'),
    action: context.tr('Create category', 'إنشاء فئة'),
    fields: [
      TextField(
        controller: name,
        decoration: InputDecoration(
          labelText: context.tr('Category name', 'اسم الفئة'),
        ),
      ),
    ],
    onSave: () async {
      final repository = await ref.read(repositoryProvider.future);
      await repository.addCategory(name.text);
    },
  );
}
