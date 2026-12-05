import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/localization.dart';

enum LegalDocument {
  privacy('Privacy Policy', 'سياسة الخصوصية', 'PRIVACY.md'),
  terms('Terms of Service', 'شروط الخدمة', 'TERMS.md');

  const LegalDocument(this.english, this.arabic, this.file);

  final String english;
  final String arabic;
  final String file;

  String label(BuildContext context) => context.tr(english, arabic);

  void open(BuildContext context) {
    final asset = context.tr(file, 'docs/ar/$file');
    final text = rootBundle.loadString(asset);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(label(context)),
        content: SizedBox(
          width: 540,
          child: FutureBuilder<String>(
            future: text,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(
                  context.tr(
                    'This document could not be opened.',
                    'تعذّر فتح هذه الوثيقة.',
                  ),
                );
              }
              final content = snapshot.data;
              if (content == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return Scrollbar(
                child: SingleChildScrollView(
                  primary: true,
                  child: SelectionArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final paragraph in content.trim().split(
                          RegExp(r'\r?\n\r?\n'),
                        ))
                          if (!paragraph.startsWith('# '))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: paragraph.startsWith('## ')
                                  ? Semantics(
                                      header: true,
                                      child: Text(
                                        paragraph.substring(3),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    )
                                  : Text(paragraph),
                            ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('Close', 'إغلاق')),
          ),
        ],
      ),
    );
  }
}
