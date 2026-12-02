import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/localization.dart';
import '../../app/state.dart';
import '../../core/finora_data.dart';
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
            title: context.tr('Add your first account', 'أضف حسابك الأول'),
            detail: context.tr(
              'Track a bank account, cash wallet, loan, or savings balance.',
              'تابع حساباً مصرفياً أو محفظة نقدية أو قرضاً أو رصيد ادخار.',
            ),
            action: FilledButton.icon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: Text(context.tr('Add account', 'إضافة حساب')),
            ),
          )
        else ...[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.tonalIcon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: Text(context.tr('Add account', 'إضافة حساب')),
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
                  '${_accountKindLabel(context, account.kind)} · ${account.currency}${account.archived ? context.tr(' · Archived', ' · مؤرشف') : ''}',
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

String _accountKindLabel(BuildContext context, AccountKind kind) =>
    context.tr(kind.label, switch (kind) {
      AccountKind.cash => 'محفظة نقدية',
      AccountKind.checking => 'حساب جارٍ',
      AccountKind.savings => 'حساب ادخار',
      AccountKind.creditCard => 'بطاقة ائتمان',
      AccountKind.loan => 'قرض',
      AccountKind.investment => 'استثمار',
      AccountKind.asset => 'أصل آخر',
      AccountKind.liability => 'التزام آخر',
    });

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
    title: widget.account == null
        ? context.tr('New account', 'حساب جديد')
        : context.tr('Edit account', 'تعديل الحساب'),
    action: widget.account == null
        ? context.tr('Create account', 'إنشاء حساب')
        : context.tr('Save account', 'حفظ الحساب'),
    fields: [
      TextField(
        controller: name,
        decoration: InputDecoration(
          labelText: context.tr('Account name', 'اسم الحساب'),
        ),
      ),
      if (widget.account == null) ...[
        ChoiceField(
          label: context.tr('Account type', 'نوع الحساب'),
          value: kind,
          options: {
            for (final kind in AccountKind.values)
              kind: _accountKindLabel(context, kind),
          },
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
          label: kind.isLiability
              ? context.tr('Opening balance owed', 'الرصيد المستحق عند البداية')
              : context.tr('Opening balance', 'الرصيد الافتتاحي'),
        ),
      ],
      TextField(
        controller: notes,
        decoration: InputDecoration(
          labelText: context.tr('Notes (optional)', 'ملاحظات (اختياري)'),
        ),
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
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text(context.tr('Account unavailable.', 'الحساب غير متاح.')),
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
                    tooltip: context.tr('Close', 'إغلاق'),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                formatMinor(balance, account.currency),
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              Text(_accountKindLabel(context, account.kind)),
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
                    child: Text(context.tr('Edit account', 'تعديل الحساب')),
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
                      child: Text(context.tr('Adjust balance', 'تسوية الرصيد')),
                    ),
                  TextButton(
                    onPressed: () async {
                      final confirmed = await confirmAction(
                        context,
                        account.archived
                            ? context.tr('Restore account?', 'استعادة الحساب؟')
                            : context.tr('Archive account?', 'أرشفة الحساب؟'),
                        account.archived
                            ? context.tr(
                                'You can post new transactions to this account again.',
                                'يمكنك تسجيل معاملات جديدة في هذا الحساب مجدداً.',
                              )
                            : context.tr(
                                'Existing transactions and balances remain in Finora.',
                                'تبقى المعاملات والأرصدة الحالية في Finora.',
                              ),
                        account.archived
                            ? context.tr('Restore', 'استعادة')
                            : context.tr('Archive', 'أرشفة'),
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
                            SnackBar(
                              content: Text(
                                context.tr(
                                  userError(error),
                                  'تعذّر تحديث الحساب. حاول مجدداً.',
                                ),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    child: Text(
                      account.archived
                          ? context.tr('Restore', 'استعادة')
                          : context.tr('Archive', 'أرشفة'),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: () async {
                      final confirmed = await confirmAction(
                        context,
                        context.tr(
                          'Delete ${account.name}?',
                          'حذف ${account.name}؟',
                        ),
                        context.tr(
                          'This permanently deletes the account, its transactions, and its schedules. Shared transfers are removed from both accounts. Linked goals switch to manual funding.',
                          'يؤدي هذا إلى حذف الحساب ومعاملاته وجدوله نهائياً. تُزال التحويلات المشتركة من كلا الحسابين. تتحول الأهداف المرتبطة إلى التمويل اليدوي.',
                        ),
                        context.tr('Delete account', 'حذف الحساب'),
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
                            SnackBar(
                              content: Text(
                                context.tr(
                                  userError(error),
                                  'تعذّر حذف الحساب. حاول مجدداً.',
                                ),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    child: Text(context.tr('Delete account', 'حذف الحساب')),
                  ),
                ],
              ),
              if (history.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  context.tr('Account activity', 'نشاط الحساب'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final entry in history)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.title),
                    subtitle: Text(
                      context.tr(
                        dateKey(entry.date),
                        DateFormat.yMMMd(context.finoraDateLocale)
                            .format(entry.date),
                      ),
                    ),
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
