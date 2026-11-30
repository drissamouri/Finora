import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../core/money.dart';
import 'glass.dart';
import 'localization.dart';

Future<T?> showEditor<T>(BuildContext context, Widget editor) {
  if (MediaQuery.sizeOf(context).width >= 720) {
    return showDialog<T>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 510),
          child: GlassPanel(
            frame: true,
            blur: true,
            padding: EdgeInsets.zero,
            child: editor,
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (context) => AnimatedPadding(
      duration: motion(context, 150),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: GlassPanel(
          frame: true,
          blur: true,
          padding: EdgeInsets.zero,
          child: editor,
        ),
      ),
    ),
  );
}

class EditorFrame extends StatefulWidget {
  const EditorFrame({
    super.key,
    required this.title,
    required this.fields,
    required this.onSave,
    this.action = 'Save',
  });
  final String title, action;
  final List<Widget> fields;
  final Future<void> Function() onSave;

  @override
  State<EditorFrame> createState() => _EditorFrameState();
}

class _EditorFrameState extends State<EditorFrame> {
  bool busy = false;
  Object? error;

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onSave();
      if (mounted) Navigator.pop(context, true);
    } catch (exception) {
      if (mounted) {
        setState(() {
          busy = false;
          error = exception;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                tooltip: context.tr('Close', 'إغلاق'),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AbsorbPointer(
            absorbing: busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final field in widget.fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: field,
                  ),
              ],
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  context.localizeUserError(error!),
                  style: TextStyle(color: negative(context)),
                ),
              ),
            ),
          FilledButton(
            onPressed: busy ? null : save,
            child: busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    widget.action == 'Save'
                        ? context.tr('Save', 'حفظ')
                        : widget.action,
                  ),
          ),
        ],
      ),
    ),
  );
}

class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.currency,
    this.label = 'Amount',
    this.signed = false,
  });
  final TextEditingController controller;
  final String currency, label;
  final bool signed;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: TextInputType.numberWithOptions(
      decimal: true,
      signed: signed,
    ),
    inputFormatters: [
      FilteringTextInputFormatter.allow(
        RegExp(r'[\d\u0660-\u066C\u06F0-\u06F9.,+\-\u2212 \u00a0\u202f]'),
      ),
    ],
    textDirection: TextDirection.ltr,
    decoration: InputDecoration(
      labelText: label == 'Amount' ? context.tr('Amount', 'المبلغ') : label,
      suffixText: currency,
    ),
  );
}

class CurrencyField extends StatelessWidget {
  const CurrencyField({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => ChoiceField(
    label: context.tr('Currency', 'العملة'),
    value: value,
    options: {for (final code in currencyDigits.keys) code: code},
    onChanged: (value) {
      if (value != null) onChanged(value);
    },
  );
}

class ChoiceField<T> extends StatelessWidget {
  const ChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?>? onChanged;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    key: ValueKey(value),
    isExpanded: true,
    initialValue: options.containsKey(value) ? value : null,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final item in options.entries)
        DropdownMenuItem(
          value: item.key,
          child: Text(item.value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: onChanged,
  );
}

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.lastDate,
    this.optional = false,
  });
  final String label;
  final DateTime? value, lastDate;
  final ValueChanged<DateTime?> onChanged;
  final bool optional;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          onPressed: () async {
            final date = await showDatePicker(
              context: context,
              initialDate: value ?? DateTime.now(),
              firstDate: DateTime(1900),
              lastDate: lastDate ?? DateTime(2200),
            );
            if (date != null && context.mounted) onChanged(date);
          },
          icon: const Icon(Icons.calendar_today_outlined, size: 17),
          label: Text(
            value == null
                ? label
                : '$label · ${DateFormat.yMMMd(context.finoraDateLocale).format(value!)}',
          ),
        ),
      ),
      if (optional && value != null)
        IconButton(
          onPressed: () => onChanged(null),
          tooltip: context.tr('Clear date', 'مسح التاريخ'),
          icon: const Icon(Icons.close),
        ),
    ],
  );
}
