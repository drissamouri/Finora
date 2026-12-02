import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/debt.dart';
import '../../core/finora_data.dart';
import '../../core/money.dart';
import '../../core/repository.dart';
import '../accounts/accounts.dart';

class DebtsPage extends ConsumerStatefulWidget {
  const DebtsPage({super.key});
  @override
  ConsumerState<DebtsPage> createState() => _DebtsPageState();
}

class _DebtsPageState extends ConsumerState<DebtsPage> {
  final extra = TextEditingController(text: '0');
  DebtStrategy strategy = DebtStrategy.avalanche;
  @override
  void dispose() {
    extra.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final summary = snapshot.summary(DateTime.now());
    final debts = snapshot.accounts
        .where(
          (item) =>
              item.currency == snapshot.currency &&
              item.kind.isLiability &&
              (summary.balances[item.id] ?? 0) < 0,
        )
        .toList();
    if (debts.isEmpty) {
      return PageBody(
        children: [
          EmptyPanel(
            icon: Icons.payments_outlined,
            title: 'No debt balances in ${snapshot.currency}',
            detail: 'Add a loan or credit card with an amount owed to compare payoff plans.',
            action: FilledButton(
              onPressed: () => showAccountEditor(context, snapshot.currency),
              child: const Text('Add an account'),
            ),
          ),
        ],
      );
    }
    final total = debts.fold(
      0,
      (sum, account) => sum - summary.balances[account.id]!,
    );
    final inputs = [
      for (final account in debts)
        _DebtTerms.read(
          snapshot,
          account,
        ).input(account.name, -summary.balances[account.id]!),
    ];
    final payment = inputs.fold(0, (sum, item) => sum + item.minimum);
    final ratio = summary.income <= 0 ? null : payment / summary.income;
    return PageBody(
      children: [
        GlassPanel(
          emphasis: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Outstanding principal',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                formatMinor(total, snapshot.currency),
                style: Theme.of(context).textTheme.displaySmall,
              ),
              Text(
                '${formatMinor(payment, snapshot.currency)} in configured monthly payments',
              ),
              if (ratio != null)
                Text(
                  '${(100 * ratio).toStringAsFixed(1)}% of this month’s recorded income',
                ),
            ],
          ),
        ),
        GlassPanel(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              for (final (index, account) in debts.indexed)
                ListTile(
                  leading: Icon(accountIcon(account.kind)),
                  title: Text(account.name),
                  subtitle: Text(
                    '${(inputs[index].aprBps / 100).toStringAsFixed(2)}% APR · '
                    '${formatMinor(inputs[index].minimum, snapshot.currency)} minimum',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => showEditor<bool>(
                    context,
                    _DebtTermsEditor(account: account, snapshot: snapshot),
                  ),
                ),
            ],
          ),
        ),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Payoff simulator',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 9),
              ChoiceField(
                label: 'Payment strategy',
                value: strategy,
                options: {
                  for (final item in DebtStrategy.values) item: item.label,
                },
                onChanged: (value) {
                  if (value != null) setState(() => strategy = value);
                },
              ),
              const SizedBox(height: 12),
              AmountField(
                controller: extra,
                currency: snapshot.currency,
                label: 'Extra payment per month',
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: extra,
                builder: (context, _) {
                  try {
                    final additional = parseMinor(
                      extra.text,
                      snapshot.currency,
                    );
                    if (additional < 0) {
                      throw const FormatException(
                        'Enter a positive extra payment or zero.',
                      );
                    }
                    final result = simulateDebt(inputs, additional, strategy);
                    if (result.remaining > 0) {
                      return const Text(
                        'This payment plan does not reach full repayment within the projection limit.',
                      );
                    }
                    final now = DateTime.now();
                    return Text(
                      'Estimated payoff · ${DateFormat.yMMMM().format(DateTime(now.year, now.month + result.months))}'
                      '\nEstimated interest · ${formatMinor(result.interest, snapshot.currency)}',
                    );
                  } on FormatException catch (error) {
                    return Text(
                      error.message,
                      style: TextStyle(color: negative(context)),
                    );
                  }
                },
              ),
              const SizedBox(height: 8),
              const Text(
                'The estimate applies fixed APRs monthly and assumes no new charges or fees. Record actual principal and interest in Transactions.',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DebtTerms {
  const _DebtTerms(this.apr, this.minimum);
  final int apr, minimum;

  factory _DebtTerms.read(LedgerSnapshot snapshot, LedgerAccount account) {
    final value = snapshot.preferences['debt.terms.${account.id}'];
    if (value == null) return const _DebtTerms(0, 0);
    try {
      final terms = (jsonDecode(value) as List<dynamic>).cast<int>();
      if (terms.length == 2 &&
          terms[0] >= 0 &&
          terms[0] <= 10000 &&
          terms[1] >= 0) {
        return _DebtTerms(terms[0], terms[1]);
      }
    } catch (_) {
      // The account can still be edited if its saved terms are invalid.
    }
    return const _DebtTerms(0, 0);
  }

  DebtInput input(String name, int principal) =>
      DebtInput(name, principal, apr, minimum);
}

class _DebtTermsEditor extends ConsumerStatefulWidget {
  const _DebtTermsEditor({required this.account, required this.snapshot});
  final LedgerAccount account;
  final LedgerSnapshot snapshot;

  @override
  ConsumerState<_DebtTermsEditor> createState() => _DebtTermsEditorState();
}

class _DebtTermsEditorState extends ConsumerState<_DebtTermsEditor> {
  late final terms = _DebtTerms.read(widget.snapshot, widget.account);
  late final apr = TextEditingController(text: editMinor(terms.apr, 'USD'));
  late final minimum = TextEditingController(
    text: editMinor(terms.minimum, widget.account.currency),
  );

  @override
  void dispose() {
    apr.dispose();
    minimum.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Debt terms · ${widget.account.name}',
    action: 'Save debt terms',
    fields: [
      TextField(
        controller: apr,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Annual percentage rate',
          suffixText: '%',
        ),
      ),
      AmountField(
        controller: minimum,
        currency: widget.account.currency,
        label: 'Minimum monthly payment',
      ),
    ],
    onSave: () async {
      final rate = parseMinor(apr.text, 'USD');
      final payment = parseMinor(minimum.text, widget.account.currency);
      if (rate < 0 || rate > 10000 || payment < 0) {
        throw const FormatException(
          'Enter an APR from 0 to 100 and a nonnegative payment.',
        );
      }
      final repository = await ref.read(repositoryProvider.future);
      await repository.savePreference(
        'debt.terms.${widget.account.id}',
        jsonEncode([rate, payment]),
      );
    },
  );
}
