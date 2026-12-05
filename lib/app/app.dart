import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/finora_data.dart';
import '../core/repository.dart';
import '../features/accounts/accounts.dart';
import '../features/budgets/budgets.dart';
import '../features/dashboard/dashboard.dart';
import '../features/goals/goals.dart';
import '../features/planner/planner.dart';
import '../features/recurring/recurring.dart';
import '../features/reports/reports.dart';
import '../features/settings/app_lock_ui.dart';
import '../features/settings/settings.dart';
import '../features/transactions/transactions.dart';
import '../features/transfers/transfers.dart';
import 'glass.dart';
import 'language_field.dart';
import 'localization.dart';
import 'state.dart';
import 'windows_caption.dart';

class FinoraApp extends ConsumerStatefulWidget {
  const FinoraApp({super.key});

  @override
  ConsumerState<FinoraApp> createState() => _FinoraAppState();
}

class _FinoraAppState extends ConsumerState<FinoraApp>
    with WidgetsBindingObserver {
  late final AppLockController _lock;
  bool _ledgerStarted = false;

  bool get _canShowLedger =>
      _lock.phase == AppLockPhase.disabled ||
      _lock.phase == AppLockPhase.unlocked;

  @override
  void initState() {
    super.initState();
    _lock = ref.read(appLockProvider);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _lock.setForeground(
      lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
    _ledgerStarted = _canShowLedger;
    _lock.addListener(_onLockChanged);
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
    unawaited(_lock.initialize());
  }

  void _onLockChanged() => setState(() {
    _ledgerStarted = _ledgerStarted || _canShowLedger;
  });

  bool _onKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _lock.registerActivity();
    }
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lock.setForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed && _ledgerStarted) {
      unawaited(_postScheduledTransactions());
    }
  }

  Future<void> _postScheduledTransactions() async {
    try {
      final schedules = await ref.read(recurringRepositoryProvider.future);
      if (mounted) await schedules.postDue(DateTime.now());
    } catch (_) {
      debugPrint('Finora could not update scheduled transactions.');
    }
  }

  @override
  Future<bool> didPopRoute() async => !_canShowLedger;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    _lock.removeListener(_onLockChanged);
    _lock.setForeground(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.topLeft,
    fit: StackFit.expand,
    children: [
      if (_ledgerStarted)
        // Preserve editors and returns from native pickers. Visibility hides
        // the ledger from drawing, focus, input, and accessibility while locked.
        Visibility(
          visible: _canShowLedger,
          maintainState: true,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _lock.registerActivity(),
            onPointerMove: (_) => _lock.registerActivity(),
            onPointerHover: (_) => _lock.registerActivity(),
            onPointerSignal: (_) => _lock.registerActivity(),
            onPointerPanZoomUpdate: (_) => _lock.registerActivity(),
            child: const _LedgerApp(),
          ),
        ),
      if (!_canShowLedger)
        MaterialApp(
          title: Brand.name,
          locale: ref.watch(languageProvider).value ?? finoraLocales.first,
          supportedLocales: finoraLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          theme: ledgerTheme(Brightness.dark),
          builder: (_, child) =>
              WindowsFrame(child: child ?? const SizedBox.shrink()),
          home: AppLockScreen(controller: _lock),
        ),
    ],
  );
}

class _LedgerApp extends ConsumerStatefulWidget {
  const _LedgerApp();

  @override
  ConsumerState<_LedgerApp> createState() => _LedgerAppState();
}

class _LedgerAppState extends ConsumerState<_LedgerApp> {
  final _navigation = GlobalKey<NavigatorState>();
  late final GoRouter router = GoRouter(
    navigatorKey: _navigation,
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            LedgerShell(location: state.uri.path, child: child),
        routes: [
          for (final destination in Destination.values)
            GoRoute(
              path: destination.path,
              pageBuilder: (context, state) => CustomTransitionPage<void>(
                key: state.pageKey,
                child: destination.page,
                transitionDuration: motion(context),
                reverseTransitionDuration: motion(context),
                transitionsBuilder: (context, animation, secondary, child) =>
                    FadeTransition(opacity: animation, child: child),
              ),
            ),
        ],
      ),
    ],
  );

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ledgerProvider);
    final preferences = state.value?.preferences ?? const <String, String>{};
    final themeMode = switch (preferences['theme']) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    final accent = switch (preferences['accent']) {
      'mint' => Brand.mint,
      'sky' => Brand.sky,
      _ => Brand.accent,
    };
    final contrast = preferences['highContrast'] == 'true';
    final light = ledgerTheme(
      Brightness.light,
      accent: accent,
      highContrast: contrast,
    );
    final dark = ledgerTheme(
      Brightness.dark,
      accent: accent,
      highContrast: contrast,
    );
    void search() {
      final snapshot = ref.read(ledgerProvider).value;
      final target = _navigation.currentContext;
      if (snapshot != null && target != null) {
        showLedgerSearch(target, snapshot);
      }
    }

    Widget wrap(BuildContext context, Widget? child) => GlassEffects(
      opaque: contrast || preferences['opaque'] == 'true',
      reducedMotion: preferences['reducedMotion'] == 'true',
      child: WindowsFrame(
        search: state.value?.initialized == true ? search : null,
        child: child ?? const SizedBox.shrink(),
      ),
    );

    if (state.value?.initialized == true) {
      return MaterialApp.router(
        title: Brand.name,
        locale: ref.watch(languageProvider).value ?? finoraLocales.first,
        supportedLocales: finoraLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        debugShowCheckedModeBanner: false,
        themeMode: themeMode,
        theme: light,
        darkTheme: dark,
        builder: wrap,
        routerConfig: router,
      );
    }
    return MaterialApp(
      title: Brand.name,
      locale: ref.watch(languageProvider).value ?? finoraLocales.first,
      supportedLocales: finoraLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: light,
      darkTheme: dark,
      builder: wrap,
      home: state.when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (error, stack) => Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: EmptyPanel(
                    icon: Icons.lock_outline,
                    title: context.tr(
                      'Unable to open Finora',
                      'تعذر فتح Finora',
                    ),
                    detail: context.tr(
                      'Check that this device can access its secure storage, then try again.',
                      'تحقق من إمكانية الوصول إلى التخزين الآمن على هذا الجهاز، ثم حاول مجددًا.',
                    ),
                    action: FilledButton(
                      onPressed: () {
                        ref.invalidate(repositoryProvider);
                        ref.invalidate(ledgerProvider);
                      },
                      child: Text(context.tr('Try again', 'حاول مجددًا')),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        data: (_) => const OnboardingScreen(),
      ),
    );
  }
}

enum Destination {
  dashboard('/', 'Dashboard', Icons.space_dashboard_outlined, DashboardPage()),
  transactions(
    '/transactions',
    'Transactions',
    Icons.receipt_long_outlined,
    TransactionsPage(),
  ),
  transfers('/transfers', 'Transfers', Icons.swap_horiz, TransfersPage()),
  accounts(
    '/accounts',
    'Accounts',
    Icons.account_balance_wallet_outlined,
    AccountsPage(),
  ),
  goals('/goals', 'Goals', Icons.flag_outlined, GoalsPage()),
  subscriptions(
    '/subscriptions',
    'Subscriptions',
    Icons.subscriptions_outlined,
    SubscriptionsPage(),
  ),
  analytics(
    '/analytics',
    'Analytics',
    Icons.insights_outlined,
    AnalyticsPage(),
  ),
  reports('/reports', 'Reports', Icons.summarize_outlined, ReportsPage()),
  budgets(
    '/budgets',
    'Budgets',
    Icons.pie_chart_outline_rounded,
    BudgetsPage(),
  ),
  planner(
    '/planner',
    'Financial planner',
    Icons.timeline_rounded,
    PlannerPage(),
  ),
  settings('/settings', 'Settings', Icons.tune_outlined, SettingsPage()),
  more('/more', 'More', Icons.grid_view_rounded, MorePage());

  const Destination(this.path, this.label, this.icon, this.page);
  final String path, label;
  final IconData icon;
  final Widget page;

  String localizedLabel(BuildContext context) =>
      context.tr(label, switch (this) {
        dashboard => 'لوحة التحكم',
        transactions => 'المعاملات',
        transfers => 'التحويلات',
        accounts => 'الحسابات',
        goals => 'الأهداف',
        subscriptions => 'الاشتراكات',
        analytics => 'التحليلات',
        reports => 'التقارير',
        budgets => 'الميزانيات',
        planner => 'المخطط المالي',
        settings => 'الإعدادات',
        more => 'المزيد',
      });

  bool get isPlanningTool => this == budgets || this == planner;

  bool get isPrimary =>
      this == dashboard ||
      this == transactions ||
      this == goals ||
      this == transfers;
}

final _keyboardDestinations = {
  LogicalKeyboardKey.digit1: Destination.dashboard,
  LogicalKeyboardKey.digit2: Destination.transactions,
  LogicalKeyboardKey.digit3: Destination.accounts,
  LogicalKeyboardKey.digit4: Destination.goals,
  LogicalKeyboardKey.digit5: Destination.transfers,
  LogicalKeyboardKey.digit6: Destination.subscriptions,
  LogicalKeyboardKey.digit7: Destination.analytics,
  LogicalKeyboardKey.digit8: Destination.reports,
  LogicalKeyboardKey.digit9: Destination.settings,
};

bool get _usesCommandKey => defaultTargetPlatform == TargetPlatform.macOS;
String get _shortcutModifier => _usesCommandKey ? '⌘' : 'Ctrl';

SingleActivator _modifiedKey(LogicalKeyboardKey key) => SingleActivator(
  key,
  control: !_usesCommandKey,
  meta: _usesCommandKey,
  includeRepeats: false,
);

void _showKeyboardShortcuts(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('Keyboard shortcuts', 'اختصارات لوحة المفاتيح')),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (label, keys) in [
                (
                  context.tr('Move focus', 'التنقل بين عناصر التحكم'),
                  'Tab / Shift+Tab',
                ),
                (
                  context.tr('Activate focused control', 'تنشيط العنصر المحدد'),
                  'Enter / Space',
                ),
                (context.tr('Close a dialog', 'إغلاق نافذة الحوار'), 'Esc'),
                (
                  context.tr('Search Finora', 'البحث في Finora'),
                  '$_shortcutModifier+K',
                ),
                (
                  context.tr(
                    'Add transaction from Dashboard',
                    'إضافة معاملة من لوحة التحكم',
                  ),
                  '$_shortcutModifier+N',
                ),
                for (final MapEntry(:key, :value)
                    in _keyboardDestinations.entries)
                  (
                    value.localizedLabel(context),
                    '$_shortcutModifier+${key.keyLabel}',
                  ),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(child: Text(label)),
                      const SizedBox(width: 12),
                      Text(keys, textDirection: TextDirection.ltr),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Close', 'إغلاق')),
        ),
      ],
    ),
  );
}

class LedgerShell extends ConsumerWidget {
  const LedgerShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = Destination.values.firstWhere(
      (item) => item.path == location,
      orElse: () => Destination.dashboard,
    );
    final active = current.isPlanningTool ? Destination.analytics : current;
    final canAdd = current == Destination.dashboard;
    void navigate(Destination destination) => context.go(destination.path);
    void add() {
      final snapshot = ref.read(ledgerProvider).value;
      if (snapshot != null) {
        showEntryEditor(context, ref, snapshot);
      }
    }

    void search() {
      final snapshot = ref.read(ledgerProvider).value;
      if (snapshot != null) showLedgerSearch(context, snapshot);
    }

    final layout = SafeArea(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final wide =
              !_androidNavigation(context) &&
              bounds.maxWidth >= (usesWindowsCaption ? 775 : 910);
          final androidDock = !wide && _androidNavigation(context);
          final toolbar = _LedgerToolbar(
            title: current.localizedLabel(context),
            desktop: wide,
            search: search,
            add: canAdd && !androidDock ? add : null,
            more: androidDock ? () => navigate(Destination.more) : null,
          );
          if (!wide) {
            return Column(
              children: [
                toolbar,
                Expanded(child: child),
                _MobileDock(
                  current: active,
                  navigate: navigate,
                  android: androidDock,
                  add: canAdd ? add : null,
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 0, 10),
                child: SizedBox(
                  width: bounds.maxWidth >= 1240 ? 186 : 172,
                  child: _LedgerSidebar(
                    current: active,
                    navigate: navigate,
                    showBrand: !usesWindowsCaption,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    toolbar,
                    Expanded(child: child),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    return CallbackShortcuts(
      bindings: {
        if (canAdd) _modifiedKey(LogicalKeyboardKey.keyN): add,
        _modifiedKey(LogicalKeyboardKey.keyK): search,
        _modifiedKey(LogicalKeyboardKey.keyF): search,
        for (final MapEntry(:key, :value) in _keyboardDestinations.entries)
          _modifiedKey(key): () => navigate(value),
        const SingleActivator(
          LogicalKeyboardKey.f1,
          includeRepeats: false,
        ): () =>
            _showKeyboardShortcuts(context),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: FocusTraversalGroup(
            child: usesWindowsCaption ? layout : LedgerBackdrop(child: layout),
          ),
        ),
      ),
    );
  }
}

class _LedgerToolbar extends StatelessWidget {
  const _LedgerToolbar({
    required this.title,
    required this.desktop,
    required this.search,
    this.add,
    this.more,
  });
  final String title;
  final bool desktop;
  final VoidCallback search;
  final VoidCallback? add, more;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final heading = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: desktop
          ? theme.textTheme.headlineLarge
          : theme.textTheme.headlineSmall,
    );
    final addLabel = context.tr('Add transaction', 'إضافة معاملة');
    final tools = [
      if (!desktop && !usesWindowsCaption)
        _GlassAction(
          tooltip: context.tr(
            'Search ($_shortcutModifier+K)',
            'بحث ($_shortcutModifier+K)',
          ),
          icon: Icons.search_rounded,
          onPressed: search,
        ),
      if (!desktop && !usesWindowsCaption && add != null)
        const SizedBox(width: 7),
      if (desktop && add != null)
        FilledButton.icon(
          onPressed: add,
          icon: const Icon(Icons.add_rounded, size: 19),
          label: Text(addLabel),
        )
      else if (add != null)
        IconButton.filled(
          tooltip: addLabel,
          onPressed: add,
          icon: const Icon(Icons.add_rounded),
        ),
    ];
    if (!desktop) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 14, 9),
        child: Row(
          textDirection: more == null ? null : TextDirection.ltr,
          children: [
            if (!usesWindowsCaption) ...[
              const BrandMark(size: 34),
              const SizedBox(width: 11),
            ],
            Expanded(child: heading),
            ...tools,
            if (more != null) ...[
              const SizedBox(width: 7),
              _GlassAction(
                tooltip: context.tr('More', 'المزيد'),
                icon: Icons.grid_view_rounded,
                onPressed: more!,
              ),
            ],
          ],
        ),
      );
    }
    if (usesWindowsCaption) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 7, 20, 7),
        child: GlassPanel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          child: Row(
            children: [
              Expanded(child: heading),
              const SizedBox(width: 12),
              ...tools,
            ],
          ),
        ),
      );
    }
    final dark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 13, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Material(
                      color: dark
                          ? const Color(0xFF333138)
                          : Colors.white.withValues(alpha: .49),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: colors.outline.withValues(alpha: .18),
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: search,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.search_rounded,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  context.tr(
                                    'Search Finora',
                                    'البحث في Finora',
                                  ),
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Text(
                                '$_shortcutModifier K',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ...tools,
            ],
          ),
          const SizedBox(height: 14),
          heading,
        ],
      ),
    );
  }
}

class _GlassAction extends StatelessWidget {
  const _GlassAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => GlassPanel(
    padding: EdgeInsets.zero,
    child: IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 21),
      onPressed: onPressed,
    ),
  );
}

class _LedgerSidebar extends StatelessWidget {
  const _LedgerSidebar({
    required this.current,
    required this.navigate,
    required this.showBrand,
  });
  final Destination current;
  final ValueChanged<Destination> navigate;
  final bool showBrand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(10, 15, 10, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showBrand)
            Padding(
              padding: const EdgeInsets.fromLTRB(7, 0, 5, 24),
              child: Row(
                children: [
                  const BrandMark(size: 37),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      Brand.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final (label, items) in [
                  (
                    context.tr('Workspace', 'مساحة العمل'),
                    const [
                      Destination.dashboard,
                      Destination.transactions,
                      Destination.transfers,
                      Destination.accounts,
                      Destination.goals,
                      Destination.subscriptions,
                    ],
                  ),
                  (
                    context.tr('Analysis', 'التحليل'),
                    const [
                      Destination.analytics,
                      Destination.reports,
                      Destination.settings,
                    ],
                  ),
                ]) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(11, 7, 6, 6),
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final destination in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: ListTile(
                        minTileHeight: 44,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                        ),
                        horizontalTitleGap: 9,
                        minLeadingWidth: 20,
                        leading: Icon(destination.icon, size: 18),
                        title: Text(
                          destination.localizedLabel(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        titleTextStyle: theme.textTheme.labelLarge,
                        selected: current == destination,
                        selectedColor: colors.primary,
                        selectedTileColor: colors.primary.withValues(
                          alpha: theme.brightness == Brightness.dark
                              ? .16
                              : .115,
                        ),
                        onTap: () => navigate(destination),
                      ),
                    ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: IconButton(
              alignment: AlignmentDirectional.centerStart,
              tooltip: context.tr(
                'Keyboard shortcuts (F1)',
                'اختصارات لوحة المفاتيح (F1)',
              ),
              onPressed: () => _showKeyboardShortcuts(context),
              icon: const Icon(Icons.keyboard_outlined, size: 19),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 12, 0, 0),
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 15,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    context.tr('On this device', 'على هذا الجهاز'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

bool _androidNavigation(BuildContext context) =>
    defaultTargetPlatform == TargetPlatform.android &&
    (Platform.isAndroid || MediaQuery.sizeOf(context).width < 910);

const _androidTabs = [
  Destination.dashboard,
  Destination.subscriptions,
  Destination.transfers,
  Destination.goals,
];

class _MobileDock extends StatelessWidget {
  const _MobileDock({
    required this.current,
    required this.navigate,
    required this.android,
    this.add,
  });

  final Destination current;
  final ValueChanged<Destination> navigate;
  final bool android;
  final VoidCallback? add;
  static const items = [
    Destination.dashboard,
    Destination.transactions,
    Destination.transfers,
    Destination.goals,
    Destination.more,
  ];

  String label(BuildContext context, Destination item) => switch (item) {
    Destination.dashboard => context.tr('Home', 'الرئيسية'),
    Destination.transactions => context.tr('Activity', 'النشاط'),
    _ => item.localizedLabel(context),
  };

  @override
  Widget build(BuildContext context) {
    final index = items.indexOf(current);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 9),
      child: GlassPanel(
        blur: true,
        emphasis: true,
        padding: EdgeInsets.zero,
        child: android
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          for (final tab in _androidTabs)
                            Expanded(
                              child: Semantics(
                                selected: tab == current,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    minimumSize: const Size(0, 62),
                                    foregroundColor: tab == current
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                  ),
                                  onPressed: () => navigate(tab),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      DecoratedBox(
                                        decoration: ShapeDecoration(
                                          shape: const StadiumBorder(),
                                          color: tab == current
                                              ? scheme.primary.withValues(
                                                  alpha: .16,
                                                )
                                              : Colors.transparent,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 4,
                                          ),
                                          child: Icon(tab.icon, size: 22),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          label(context, tab),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (add != null)
                      IconButton.filled(
                        tooltip: context.tr('Add transaction', 'إضافة معاملة'),
                        onPressed: add,
                        icon: const Icon(Icons.add_rounded),
                      ),
                  ],
                ),
              )
            : NavigationBar(
                height: 63,
                selectedIndex: index < 0 ? items.length - 1 : index,
                onDestinationSelected: (index) => navigate(items[index]),
                destinations: [
                  for (final item in items)
                    NavigationDestination(
                      icon: Icon(item.icon),
                      label: label(context, item),
                    ),
                ],
              ),
      ),
    );
  }
}

class MorePage extends StatelessWidget {
  const MorePage({super.key});
  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      for (final item in Destination.values.where(
        (item) =>
            !item.isPlanningTool &&
            item != Destination.more &&
            (_androidNavigation(context)
                ? !_androidTabs.contains(item)
                : !item.isPrimary),
      ))
        GlassPanel(
          padding: const EdgeInsets.all(4),
          child: ListTile(
            leading: Icon(item.icon),
            title: Text(item.localizedLabel(context)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(item.path),
          ),
        ),
    ],
  );
}

void showLedgerSearch(BuildContext origin, LedgerSnapshot snapshot) {
  final navigation = GoRouter.of(origin);
  showDialog<void>(
    context: origin,
    builder: (dialog) {
      var query = '';
      return StatefulBuilder(
        builder: (context, setState) {
          final destinations = Destination.values.where(
            (item) =>
                item != Destination.more &&
                (item.label.toLowerCase().contains(query) ||
                    item.localizedLabel(context).toLowerCase().contains(query)),
          );
          final Iterable<Entry> entries = query.isEmpty
              ? const []
              : snapshot.entries
                    .where(
                      (entry) =>
                          '${entry.title} ${entry.notes} ${entry.category ?? ''}'
                              .toLowerCase()
                              .contains(query),
                    )
                    .take(8);
          final Iterable<LedgerAccount> accounts = query.isEmpty
              ? const []
              : snapshot.standaloneAccounts
                    .where((item) => item.name.toLowerCase().contains(query))
                    .take(6);
          final Iterable<LedgerGoal> goals = query.isEmpty
              ? const []
              : snapshot.goals
                    .where((item) => item.name.toLowerCase().contains(query))
                    .take(6);
          return AlertDialog(
            title: Text(context.tr('Search Finora', 'البحث في Finora')),
            content: SizedBox(
              width: 470,
              height:
                  (MediaQuery.sizeOf(context).height -
                          MediaQuery.viewInsetsOf(context).bottom -
                          150)
                      .clamp(130.0, 360.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: context.tr(
                        'Find a section, account, goal, or transaction',
                        'ابحث عن قسم أو حساب أو هدف أو معاملة',
                      ),
                    ),
                    onChanged: (value) =>
                        setState(() => query = value.trim().toLowerCase()),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final item in destinations)
                          ListTile(
                            leading: Icon(item.icon),
                            title: Text(item.label),
                            onTap: () {
                              Navigator.pop(dialog);
                              navigation.go(item.path);
                            },
                          ),
                        for (final entry in entries)
                          ListTile(
                            leading: const Icon(Icons.receipt_long_outlined),
                            title: Text(entry.title),
                            onTap: () {
                              Navigator.pop(dialog);
                              if (origin.mounted) {
                                showTransactionDetails(origin, snapshot, entry);
                              }
                            },
                          ),
                        for (final account in accounts)
                          ListTile(
                            leading: Icon(accountIcon(account.kind)),
                            title: Text(account.name),
                            subtitle: Text(dialog.tr('Account', 'حساب')),
                            onTap: () {
                              Navigator.pop(dialog);
                              if (origin.mounted) {
                                showAccountDetails(origin, account.id);
                              }
                            },
                          ),
                        for (final goal in goals)
                          ListTile(
                            leading: const Icon(Icons.flag_outlined),
                            title: Text(goal.name),
                            subtitle: Text(
                              dialog.tr('Savings goal', 'هدف ادخار'),
                            ),
                            onTap: () {
                              Navigator.pop(dialog);
                              if (origin.mounted) {
                                showGoalDetails(origin, goal.id);
                              }
                            },
                          ),
                        if (destinations.isEmpty &&
                            entries.isEmpty &&
                            accounts.isEmpty &&
                            goals.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              dialog.tr(
                                'No matching results.',
                                'لا توجد نتائج مطابقة.',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
