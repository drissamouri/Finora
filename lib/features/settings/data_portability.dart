import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/backup.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import 'csv_import_page.dart';

class DataPortability extends ConsumerWidget {
  const DataPortability({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(ledgerProvider).value;
    Future<void> export({required bool json}) async {
      final allowed = await confirmAction(
        context,
        'Export unencrypted data?',
        'The file will contain readable financial records. Choose a private location.',
        'Export',
      );
      if (!allowed || !context.mounted) return;
      try {
        final repository = await ref.read(repositoryProvider.future);
        final String data;
        if (json) {
          data = const JsonEncoder.withIndent('  ')
              .convert(await LedgerBackup(repository.db).exportData());
        } else {
          final snapshot = await repository.watch().first;
          final accounts = {
            for (final account in snapshot.accounts) account.id: account,
          };
          final rows = [
            [
              'Date',
              'Description',
              'Type',
              'Amount',
              'Currency',
              'Account',
              'Destination',
              'Category',
              'Notes',
              'Destination amount',
              'Destination currency',
            ],
            for (final entry in snapshot.entries)
              [
                dateKey(entry.date),
                entry.title,
                entry.kind.label,
                editMinor(entry.minor, accounts[entry.accountId]!.currency),
                accounts[entry.accountId]!.currency,
                accounts[entry.accountId]!.name,
                accounts[entry.destinationId]?.name ?? '',
                entry.category ?? '',
                entry.notes,
                entry.destinationId == null
                    ? ''
                    : editMinor(
                        entry.destinationChange,
                        accounts[entry.destinationId]!.currency,
                      ),
                accounts[entry.destinationId]?.currency ?? '',
              ],
          ];
          data = rows
              .map(
                (row) => row.indexed
                    .map(
                      (item) => _csvCell(
                        item.$2,
                        numeric: item.$1 == 3 || item.$1 == 9,
                      ),
                    )
                    .join(','),
              )
              .join('\r\n');
        }
        final uri = await FilePicker.saveFile(
          fileName:
              'glassledger-${dateKey(DateTime.now())}.${json ? 'json' : 'csv'}',
          bytes: Uint8List.fromList(utf8.encode(data)),
        );
        if (uri != null && context.mounted) _message(context, 'Export saved.');
      } catch (error) {
        if (context.mounted) _message(context, userError(error));
      }
    }

    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Data and backups',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (snapshot != null)
                OutlinedButton.icon(
                  onPressed: () => chooseCsv(context, snapshot),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Import CSV'),
                ),
              FilledButton.tonalIcon(
                onPressed: () =>
                    showEditor<bool>(context, const BackupEditor()),
                icon: const Icon(Icons.save_outlined),
                label: const Text('Create encrypted backup'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    final source = await FilePicker.pickFile(
                      type: FileType.custom,
                      allowedExtensions: ['glassledger'],
                    );
                    if (source == null || !context.mounted) return;
                    final length = await source.length();
                    if (length != null && length > maxBackupBytes) {
                      throw const FormatException(
                        'The backup file is too large.',
                      );
                    }
                    final content = BytesBuilder(copy: false);
                    await for (final chunk in source.readAsByteStream()) {
                      if (content.length + chunk.length > maxBackupBytes) {
                        throw const FormatException(
                          'The backup file is too large.',
                        );
                      }
                      content.add(chunk);
                    }
                    if (context.mounted) {
                      await showEditor<bool>(
                        context,
                        BackupEditor(bytes: content.takeBytes()),
                      );
                    }
                  } catch (error) {
                    if (context.mounted) _message(context, userError(error));
                  }
                },
                icon: const Icon(Icons.restore),
                label: const Text('Restore backup'),
              ),
              OutlinedButton(
                onPressed: () => export(json: false),
                child: const Text('Export CSV'),
              ),
              OutlinedButton(
                onPressed: () => export(json: true),
                child: const Text('Export JSON'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _csvCell(String value, {required bool numeric}) {
    final formula = !numeric && RegExp(r'^[\s]*[=+@\-]').hasMatch(value);
    final escaped = value.replaceAll('"', '""');
    return '"${formula ? "'" : ''}$escaped"';
  }
}

void _message(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

class BackupEditor extends ConsumerStatefulWidget {
  const BackupEditor({super.key, this.bytes});
  final Uint8List? bytes;
  @override
  ConsumerState<BackupEditor> createState() => _BackupEditorState();
}

class _BackupEditorState extends ConsumerState<BackupEditor> {
  final password = TextEditingController();
  bool confirm = false;
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.bytes;
    return EditorFrame(
      title: source == null
          ? 'Create encrypted backup'
          : 'Restore encrypted backup',
      action: source == null ? 'Save backup' : 'Restore ledger',
      fields: [
        TextField(
          controller: password,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: source == null
                ? 'Backup password (12 or more characters)'
                : 'Backup password',
          ),
        ),
        if (source != null)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Replace the current ledger with this backup'),
            value: confirm,
            onChanged: (value) => setState(() => confirm = value ?? false),
          )
        else
          const Text(
            'Keep the password somewhere safe. You’ll need it to restore this file.',
          ),
      ],
      onSave: () async {
        final repository = await ref.read(repositoryProvider.future);
        final backup = LedgerBackup(repository.db);
        if (source != null) {
          if (!confirm) {
            throw const FormatException(
              'Confirm that you want to replace the current ledger.',
            );
          }
          await backup.restore(source, password.text);
          if (context.mounted) _message(context, 'Ledger restored.');
        } else {
          final encrypted = await backup.create(password.text);
          final uri = await FilePicker.saveFile(
            fileName: 'glassledger-${dateKey(DateTime.now())}.glassledger',
            bytes: encrypted,
          );
          if (uri != null && context.mounted) {
            _message(context, 'Encrypted backup saved.');
          }
        }
      },
    );
  }
}
