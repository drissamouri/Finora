import 'package:material_ui/material_ui.dart';

import '../core/finora_data.dart';
import '../core/planning.dart';

const finoraLocales = [Locale('en'), Locale('ar')];

extension FinoraLocalization on BuildContext {
  Locale get finoraLocale =>
      Localizations.maybeLocaleOf(this) ?? finoraLocales.first;
  bool get isArabic => finoraLocale.languageCode == 'ar';
  String get finoraDateLocale => isArabic ? 'ar' : 'en_US';

  String tr(String english, String arabic) => isArabic ? arabic : english;

  String categoryLabel(String name) =>
      isArabic ? _categories[name] ?? name : name;

  String entryKindLabel(EntryKind kind) => tr(kind.label, switch (kind) {
    EntryKind.income => 'دخل',
    EntryKind.expense => 'مصروف',
    EntryKind.transfer => 'تحويل',
    EntryKind.refund => 'استرداد',
    EntryKind.adjustment => 'تسوية الرصيد',
    EntryKind.debtPayment => 'سداد أصل الدين',
    EntryKind.interest => 'رسوم الفائدة',
    EntryKind.savingsAllocation => 'مخصص ادخار',
  });

  String cadenceLabel(Cadence cadence) => tr(cadence.label, switch (cadence) {
    Cadence.daily => 'يوميًا',
    Cadence.weekly => 'أسبوعيًا',
    Cadence.fortnightly => 'كل أسبوعين',
    Cadence.monthly => 'شهريًا',
    Cadence.quarterly => 'كل ثلاثة أشهر',
    Cadence.yearly => 'سنويًا',
    Cadence.custom => 'عدد أيام مخصص',
  });

  String localizeUserError(Object error) => localizeMessage(userError(error));

  String localizeMessage(String message) {
    if (!isArabic || RegExp(r'[\u0600-\u06ff]').hasMatch(message)) {
      return message;
    }
    final precision = RegExp(r'^Use at most (\d+) decimal places for (\w+)\.$')
        .firstMatch(message);
    if (precision != null) {
      return 'استخدم ${precision[1]} منازل عشرية كحد أقصى لعملة ${precision[2]}.';
    }
    return _errors[message] ??
        'تعذر إتمام العملية. تحقق من البيانات وحاول مجددًا.';
  }
}

String userError(Object error) => switch (error) {
  FormatException(:final message) => message,
  ArgumentError(:final message) =>
    message?.toString() ?? 'Some values need attention.',
  _ => 'Finora could not save the change. Try again.',
};

const _categories = {
  overallCategory: 'إجمالي الإنفاق',
  'Groceries': 'البقالة',
  'Dining': 'المطاعم',
  'Housing': 'السكن',
  'Utilities': 'المرافق',
  'Transport': 'المواصلات',
  'Health': 'الصحة',
  'Shopping': 'التسوق',
  'Travel': 'السفر',
  'Entertainment': 'الترفيه',
  'Subscriptions': 'الاشتراكات',
  'Interest': 'الفوائد',
  'Salary': 'الراتب',
  'Other income': 'دخل آخر',
  'Uncategorized': 'بلا فئة',
};

const _errors = {
  'The backup file is too large.': 'ملف النسخة الاحتياطية كبير جدًا.',
  'Confirm that you want to replace your current data.':
      'أكّد استبدال بياناتك الحالية.',
  'Choose a CSV file under 4 MB.': 'اختر ملف CSV أصغر من ٤ ميغابايت.',
  'Map both the date and amount columns.': 'حدّد عمود التاريخ وعمود المبلغ.',
  'Choose different date and amount columns.':
      'اختر عمودين مختلفين للتاريخ والمبلغ.',
  'Preview the file and review at least one valid row.':
      'عاين الملف وراجع صفًا صالحًا واحدًا على الأقل.',
  'This currency pair already has a rate for that date. Edit the saved rate.':
      'يوجد سعر صرف محفوظ لهذا الزوج في ذلك التاريخ. عدّل السعر المحفوظ.',
  'Choose two different supported currencies.':
      'اختر عملتين مختلفتين مدعومتين.',

  'Unsupported currency.': 'العملة غير مدعومة.',
  'Enter a valid amount.': 'أدخل مبلغًا صالحًا.',
  'Amount is too large.': 'المبلغ كبير جدًا.',
  'Enter a positive amount.': 'أدخل مبلغًا موجبًا.',
  'The PIN is incorrect.': 'رمز القفل غير صحيح.',
  'Use 6 to 12 digits.': 'استخدم من ٦ إلى ١٢ رقمًا.',
  'This PIN action is unavailable. Try again.':
      'هذا الإجراء غير متاح حاليًا. حاول مجددًا.',
  'Finora could not access its PIN settings. Try again.':
      'تعذر على Finora الوصول إلى إعدادات القفل. حاول مجددًا.',
  'Name the account for this opening balance.':
      'أدخل اسم الحساب لهذا الرصيد الافتتاحي.',
  'The new PINs do not match.': 'الرمزان الجديدان غير متطابقين.',
  'Choose an available lock timeout.': 'اختر مدة قفل متاحة.',
  'The session was locked. Try again.': 'قُفلت الجلسة. حاول مجددًا.',
  'Too many attempts. Wait and try again.':
      'محاولات كثيرة. انتظر ثم حاول مجددًا.',
  'Choose an interval of at least one day.': 'اختر فترة لا تقل عن يوم واحد.',
  'The end date must be on or after the start date.':
      'يجب ألا يسبق تاريخ الانتهاء تاريخ البدء.',
};
