import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/csv_import.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/repository.dart';

Future<void> chooseCsv(BuildContext context, LedgerSnapshot snapshot) async {
  if (snapshot.accounts.every((account) => account.archived)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Add an active account to import into.')),
    );
    return;
  }
  try {
    final source = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    if (source == null || !context.mounted) return;
    final bytes = BytesBuilder(copy: false);
    const limit = 4 * 1024 * 1024;
    await for (final chunk in source.readAsByteStream()) {
      if (bytes.length + chunk.length > limit) {
        throw const FormatException('Choose a CSV file under 4 MB.');
      }
      bytes.add(chunk);
    }
    final file = CsvLedgerFile.parse(utf8.decode(bytes.takeBytes()));
    if (context.mounted) {
      await showEditor<bool>(
        context,
        _CsvImportEditor(file: file, snapshot: snapshot),
      );
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(userError(error))));
    }
  }
}

class _CsvImportEditor extends ConsumerStatefulWidget {
  const _CsvImportEditor({required this.file, required this.snapshot});
  final CsvLedgerFile file;
  final LedgerSnapshot snapshot;
  @override
  ConsumerState<_CsvImportEditor> createState() => _CsvImportEditorState();
}

class _CsvImportEditorState extends ConsumerState<_CsvImportEditor> {
  late final accounts = widget.snapshot.accounts
      .where((account) => !account.archived)
      .toList();
  late LedgerAccount account = accounts.first;
  late int? date = guess(['date', 'posting date', 'transaction date']);
  late int? amount = guess(['amount', 'total', 'value']);
  late int? title = guess(['description', 'merchant', 'name', 'memo']);
  late int? kind = guess(['type', 'transaction type']);
  late int? category = guess(['category']);
  late int? currency = guess(['currency', 'currency code']);
  String dateFormat = 'yyyy-MM-dd';
  String? fallback;
  bool positiveIsIncome = true;
  CsvImportPreview? preview;
  String? error;

  int? guess(List<String> labels) {
    final index = widget.file.headers.indexWhere(
      (name) => labels.contains(name.toLowerCase()),
    );
    return index < 0 ? null : index;
  }

  void change(VoidCallback update) => setState(() {
    update();
    preview = null;
    error = null;
  });

  void inspect() {
    setState(() {
      if (date == null || amount == null) {
        error = 'Map both the date and amount columns.';
        return;
      }
      try {
        preview = widget.file.preview(
          account: account,
          dateColumn: date!,
          amountColumn: amount!,
          titleColumn: title,
          kindColumn: kind,
          categoryColumn: category,
          currencyColumn: currency,
          dateFormat: dateFormat,
          fallbackCategory: fallback,
          positiveIsIncome: positiveIsIncome,
          categories: widget.snapshot.categories,
          existing: widget.snapshot.entries,
          today: DateTime.now(),
        );
        error = null;
      } on FormatException catch (exception) {
        error = exception.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final columns = {
      for (final (index, value) in widget.file.headers.indexed)
        index: '${index + 1}. ${value.isEmpty ? 'Unnamed column' : value}',
    };
    Widget field(
      String label,
      int? selected,
      ValueChanged<int?> update, {
      bool optional = true,
    }) {
      return ChoiceField<int>(
        label: label,
        value: selected ?? (optional ? -1 : null),
        options: {if (optional) -1: 'Use default', ...columns},
        onChanged: (value) => change(() => update(value == -1 ? null : value)),
      );
    }

    final result = preview;
    return EditorFrame(
      title: 'Import transactions from CSV',
      action: 'Import reviewed rows',
      fields: [
        ChoiceField<LedgerAccount>(
          label: 'Import into account',
          value: account,
          options: {
            for (final item in accounts)
              item: '${item.name} · ${item.currency}',
          },
          onChanged: (value) {
            if (value != null) change(() => account = value);
          },
        ),
        field('Date column', date, (value) => date = value, optional: false),
        ChoiceField<String>(
          label: 'Date format',
          value: dateFormat,
          options: const {
            'yyyy-MM-dd': 'Year-month-day',
            'dd/MM/yyyy': 'Day/month/year',
            'MM/dd/yyyy': 'Month/day/year',
            'dd-MM-yyyy': 'Day-month-year',
          },
          onChanged: (value) {
            if (value != null) change(() => dateFormat = value);
          },
        ),
        field(
          'Amount column',
          amount,
          (value) => amount = value,
          optional: false,
        ),
        field('Description column', title, (value) => title = value),
        field('Type column', kind, (value) => kind = value),
        field('Currency column', currency, (value) => currency = value),
        field('Category column', category, (value) => category = value),
        ChoiceField<String>(
          label: 'Category for unmatched rows',
          value: fallback ?? '',
          options: {
            '': 'Uncategorized',
            for (final item in widget.snapshot.categories) item: item,
          },
          onChanged: (value) =>
              change(() => fallback = value == '' ? null : value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: positiveIsIncome,
          title: const Text('Positive amounts are income'),
          subtitle: const Text('Applies when a row has no transaction type.'),
          onChanged: (value) => change(() => positiveIsIncome = value),
        ),
        OutlinedButton.icon(
          onPressed: inspect,
          icon: const Icon(Icons.preview_outlined),
          label: const Text('Preview import'),
        ),
        if (error != null)
          Text(error!, style: TextStyle(color: negative(context))),
        if (result != null) ...[
          Text(
            '${result.ready.length} ready · ${result.duplicates} possible duplicates · ${result.errors.length} errors',
          ),
          const Text(
            'Import skips duplicate and invalid rows. Check the sample before saving.',
          ),
          for (final entry in result.ready.take(8))
            Text(
              '${dateKey(entry.date)} · ${entry.title} · ${entry.kind.label} · ${formatMinor(entry.minor, account.currency)}',
            ),
          for (final issue in result.errors.take(8))
            Text(
              'Record ${issue.row} · ${issue.why}',
              style: TextStyle(color: negative(context)),
            ),
        ],
      ],
      onSave: () async {
        if (result == null || result.ready.isEmpty) {
          throw const FormatException(
            'Preview the file and review at least one valid row.',
          );
        }
        final repository = await ref.read(repositoryProvider.future);
        final count = await repository.importEntries(result.ready);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$count transactions imported.')),
          );
        }
      },
    );
  }
}
