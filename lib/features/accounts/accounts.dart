import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../transactions/transactions.dart';

class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    if (snapshot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final accounts = snapshot.standaloneAccounts;
    final currencies = {for (final account in accounts) account.currency};
    final balances = {
      for (final currency in currencies)
        ...snapshot.summary(DateTime.now(), currency: currency).balances,
    };
    void add() => showAccountEditor(context, snapshot.currency);
    return PageBody(
      children: [
        if (accounts.isEmpty)
          EmptyPanel(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Add your first account',
            detail:
                'Track a bank account, cash wallet, loan, or savings balance.',
            action: FilledButton.icon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: const Text('Add account'),
            ),
          )
        else ...[
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: const Text('Add account'),
            ),
          ),
          for (final account in accounts)
            GlassPanel(
              padding: const EdgeInsets.all(6),
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(accountIcon(account.kind), size: 20),
                ),
                title: Text(account.name),
                subtitle: Text(
                  '${account.kind.label} · ${account.currency}${account.archived ? ' · Archived' : ''}',
                ),
                trailing: Text(
                  formatMinor(balances[account.id]!, account.currency),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                onTap: () => showAccountDetails(context, account.id),
              ),
            ),
        ],
      ],
    );
  }
}

IconData accountIcon(AccountKind kind) => switch (kind) {
  AccountKind.savings => Icons.savings_outlined,
  AccountKind.creditCard => Icons.credit_card,
  AccountKind.investment => Icons.show_chart,
  AccountKind.loan || AccountKind.liability => Icons.payments_outlined,
  AccountKind.cash => Icons.account_balance_wallet_outlined,
  _ => Icons.account_balance_outlined,
};

Future<bool?> showAccountEditor(
  BuildContext context,
  String currency, {
  LedgerAccount? account,
}) => showEditor<bool>(
  context,
  AccountEditor(currency: currency, account: account),
);

class AccountEditor extends ConsumerStatefulWidget {
  const AccountEditor({super.key, required this.currency, this.account});
  final String currency;
  final LedgerAccount? account;
  @override
  ConsumerState<AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends ConsumerState<AccountEditor> {
  late final name = TextEditingController(text: widget.account?.name);
  late final notes = TextEditingController(text: widget.account?.notes);
  final opening = TextEditingController();
  late String currency = widget.account?.currency ?? widget.currency;
  late AccountKind kind = widget.account?.kind ?? AccountKind.checking;

  @override
  void dispose() {
    name.dispose();
    notes.dispose();
    opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.account == null ? 'New account' : 'Edit account',
    action: widget.account == null ? 'Create account' : 'Save account',
    fields: [
      TextField(
        controller: name,
        decoration: const InputDecoration(labelText: 'Account name'),
      ),
      if (widget.account == null) ...[
        ChoiceField(
          label: 'Account type',
          value: kind,
          options: {for (final kind in AccountKind.values) kind: kind.label},
          onChanged: (value) {
            if (value != null) setState(() => kind = value);
          },
        ),
        CurrencyField(
          value: currency,
          onChanged: (value) => setState(() => currency = value),
        ),
        AmountField(
          controller: opening,
          currency: currency,
          signed: !kind.isLiability,
          label: kind.isLiability ? 'Opening balance owed' : 'Opening balance',
        ),
      ],
      TextField(
        controller: notes,
        decoration: const InputDecoration(labelText: 'Notes (optional)'),
      ),
    ],
    onSave: () async {
      final repository = await ref.read(repositoryProvider.future);
      final account = widget.account;
      if (account == null) {
        final value = opening.text.trim().isEmpty
            ? 0
            : parseMinor(opening.text, currency);
        await repository.addAccount(
          name.text,
          currency,
          kind,
          kind.isLiability ? -value.abs() : value,
          notes: notes.text,
        );
      } else {
        await repository.updateAccount(
          account.id,
          name.text,
          notes.text,
          archived: account.archived,
        );
      }
    },
  );
}

void showAccountDetails(BuildContext context, String accountId) {
  final pageContext = context;
  showEditor<void>(
    context,
    Consumer(
      builder: (context, ref, _) {
        final snapshot = ref.watch(ledgerProvider).value;
        final account = snapshot?.accounts
            .where((account) => account.id == accountId)
            .firstOrNull;
        if (snapshot == null || account == null) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Account unavailable.'),
          );
        }
        final balance = snapshot
            .summary(DateTime.now(), currency: account.currency)
            .balances[account.id]!;
        final history = snapshot.entries
            .where(
              (entry) =>
                  entry.accountId == account.id ||
                  entry.destinationId == account.id,
            )
            .take(20);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      account.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                formatMinor(balance, account.currency),
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              Text(account.kind.label),
              if (account.notes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(account.notes),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      showAccountEditor(
                        pageContext,
                        account.currency,
                        account: account,
                      );
                    },
                    child: const Text('Edit account'),
                  ),
                  if (!account.archived)
                    OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        showEntryEditor(
                          pageContext,
                          ref,
                          snapshot,
                          initialKind: EntryKind.adjustment,
                          initialAccount: account.id,
                        );
                      },
                      child: const Text('Adjust balance'),
                    ),
                  TextButton(
                    onPressed: () async {
                      final confirmed = await confirmAction(
                        context,
                        account.archived
                            ? 'Restore account?'
                            : 'Archive account?',
                        account.archived
                            ? 'You can post new transactions to this account again.'
                            : 'Existing transactions and balances remain in the ledger.',
                        account.archived ? 'Restore' : 'Archive',
                      );
                      if (!confirmed || !context.mounted) return;
                      try {
                        final repository = await ref.read(
                          repositoryProvider.future,
                        );
                        await repository.updateAccount(
                          account.id,
                          account.name,
                          account.notes,
                          archived: !account.archived,
                        );
                      } catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(userError(error))),
                          );
                        }
                      }
                    },
                    child: Text(account.archived ? 'Restore' : 'Archive'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: () async {
                      final confirmed = await confirmAction(
                        context,
                        'Delete ${account.name}?',
                        'This permanently deletes the account, its transactions, and its schedules. Shared transfers are removed from both accounts. Linked goals switch to manual funding.',
                        'Delete account',
                        destructive: true,
                      );
                      if (!confirmed || !context.mounted) return;
                      try {
                        final repository = await ref.read(
                          repositoryProvider.future,
                        );
                        await repository.deleteAccount(account.id);
                        if (context.mounted &&
                            ModalRoute.of(context)?.isCurrent == true) {
                          Navigator.pop(context);
                        }
                      } catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(userError(error))),
                          );
                        }
                      }
                    },
                    child: const Text('Delete account'),
                  ),
                ],
              ),
              if (history.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'Account activity',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final entry in history)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.title),
                    subtitle: Text(dateKey(entry.date)),
                    trailing: Text(
                      formatMinor(
                        entry.accountId == account.id
                            ? entry.sourceChange
                            : entry.destinationChange,
                        account.currency,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      showTransactionDetails(pageContext, snapshot, entry);
                    },
                  ),
              ],
            ],
          ),
        );
      },
    ),
  );
}
