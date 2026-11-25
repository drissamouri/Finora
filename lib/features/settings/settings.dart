import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/money.dart';

import 'app_lock_ui.dart';
import 'currency_rates.dart';
import 'data_portability.dart';

const themeOptions = {
  'dark': 'Dark',
  'light': 'Light',
  'system': 'Follow device',
};
const accentOptions = {
  'lavender': 'Lavender',
  'mint': 'Mint',
  'sky': 'Sky blue',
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
  String? error;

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
          error = userError(exception);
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
                      alignment: Alignment.centerLeft,
                      child: BrandMark(size: 57),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Welcome to ${Brand.name}',
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Track what comes in, what goes out, and what you’re saving for. Your ledger is stored on this device and works offline.',
                    ),
                    const SizedBox(height: 22),
                    CurrencyField(
                      value: currency,
                      onChanged: (value) => setState(() => currency = value),
                    ),
                    const SizedBox(height: 12),
                    ChoiceField(
                      label: 'Appearance',
                      value: theme,
                      options: themeOptions,
                      onChanged: (value) {
                        if (value != null) setState(() => theme = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: account,
                      decoration: const InputDecoration(
                        labelText: 'First account (optional)',
                        hintText: 'Checking',
                      ),
                    ),
                    const SizedBox(height: 12),
                    AmountField(
                      controller: balance,
                      currency: currency,
                      signed: true,
                      label: 'Opening balance (optional)',
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            error!,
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
                          : const Text('Open my ledger'),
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
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(userError(error))));
        }
      }
    }

    return PageBody(
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Appearance', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 13),
              ChoiceField(
                label: 'Theme',
                value: prefs['theme'] ?? 'dark',
                options: themeOptions,
                onChanged: (value) {
                  if (value != null) setValue('theme', value);
                },
              ),
              const SizedBox(height: 12),
              ChoiceField(
                label: 'Accent',
                value: prefs['accent'] ?? 'lavender',
                options: accentOptions,
                onChanged: (value) {
                  if (value != null) setValue('accent', value);
                },
              ),
              for (final (key, label) in [
                ('opaque', 'Reduce transparency'),
                ('reducedMotion', 'Reduce motion'),
                ('highContrast', 'High contrast'),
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
                'Ledger preferences',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 13),
              CurrencyField(
                value: snapshot.currency,
                onChanged: (value) => setValue('currency', value),
              ),
              const SizedBox(height: 9),
              const Text(
                'The dashboard shows accounts and activity in your selected reporting currency.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.label_outline),
                label: const Text('Create category'),
                onPressed: () =>
                    showEditor<bool>(context, const CategoryEditor()),
              ),
            ],
          ),
        ),
        const CurrencyRates(),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Dashboard', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              for (final (key, title) in [
                ('showSafeToSpend', 'Available to spend'),
                ('showUpcoming', 'Upcoming payments'),
                ('showGoals', 'Savings goals'),
              ])
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(title),
                  value: prefs[key] != 'false',
                  onChanged: (value) => setValue(key, value.toString()),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Cash reserve'),
                subtitle: Text(
                  formatMinor(
                    int.tryParse(
                          prefs['reserve.${snapshot.currency}'] ?? '0',
                        ) ??
                        0,
                    snapshot.currency,
                  ),
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => showEditor<bool>(
                  context,
                  ReserveEditor(
                    currency: snapshot.currency,
                    current:
                        int.tryParse(
                          prefs['reserve.${snapshot.currency}'] ?? '0',
                        ) ??
                        0,
                  ),
                ),
              ),
            ],
          ),
        ),
        const AppLockSettings(),
        const DataPortability(),
        const GlassPanel(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.lock_outline),
            title: Text('Local encrypted storage'),
            subtitle: Text('GlassLedger stores your data on this device.'),
          ),
        ),
      ],
    );
  }
}

class ReserveEditor extends ConsumerStatefulWidget {
  const ReserveEditor({
    super.key,
    required this.currency,
    required this.current,
  });
  final String currency;
  final int current;
  @override
  ConsumerState<ReserveEditor> createState() => _ReserveEditorState();
}

class _ReserveEditorState extends ConsumerState<ReserveEditor> {
  late final amount = TextEditingController(
    text: editMinor(widget.current, widget.currency),
  );
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Cash reserve',
    fields: [
      const Text(
        'GlassLedger sets this amount aside when estimating how much you can spend.',
      ),
      AmountField(
        controller: amount,
        currency: widget.currency,
        label: 'Reserve amount',
      ),
    ],
    onSave: () async {
      final value = parseMinor(amount.text, widget.currency);
      if (value < 0) {
        throw const FormatException('Enter zero or a positive amount.');
      }
      final repository = await ref.read(repositoryProvider.future);
      await repository.savePreference(
        'reserve.${widget.currency}',
        value.toString(),
      );
    },
  );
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
    title: 'Create category',
    action: 'Create category',
    fields: [
      TextField(
        controller: name,
        decoration: const InputDecoration(labelText: 'Category name'),
      ),
    ],
    onSave: () async {
      final repository = await ref.read(repositoryProvider.future);
      await repository.addCategory(name.text);
    },
  );
}
