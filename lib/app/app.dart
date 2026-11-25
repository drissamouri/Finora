import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/ledger.dart';
import '../core/repository.dart';
import '../features/accounts/accounts.dart';
import '../features/budgets/budgets.dart';
import '../features/dashboard/dashboard.dart';
import '../features/debts/debts.dart';
import '../features/goals/goals.dart';
import '../features/investments/investments.dart';
import '../features/planner/planner.dart';
import '../features/recurring/recurring.dart';
import '../features/reports/reports.dart';
import '../features/settings/app_lock_ui.dart';
import '../features/settings/settings.dart';
import '../features/transactions/transactions.dart';
import 'glass.dart';
import 'state.dart';

class GlassLedgerApp extends ConsumerStatefulWidget {
  const GlassLedgerApp({super.key});

  @override
  ConsumerState<GlassLedgerApp> createState() => _GlassLedgerAppState();
}

class _GlassLedgerAppState extends ConsumerState<GlassLedgerApp>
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
          debugShowCheckedModeBanner: false,
          theme: ledgerTheme(Brightness.dark),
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
  late final GoRouter router = GoRouter(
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
      'mint' => const Color(0xFF80E3CF),
      'sky' => const Color(0xFF94C7FF),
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
    Widget wrap(BuildContext context, Widget? child) => GlassEffects(
      opaque: contrast || preferences['opaque'] == 'true',
      reducedMotion: preferences['reducedMotion'] == 'true',
      child: child ?? const SizedBox.shrink(),
    );

    if (state.value?.initialized == true) {
      return MaterialApp.router(
        title: Brand.name,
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
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: light,
      darkTheme: dark,
      builder: wrap,
      home: state.when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (error, stack) => Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyPanel(
                  icon: Icons.lock_outline,
                  title: 'Unable to open the ledger',
                  detail: 'Check that this device can access its secure storage, then try again.',
                  action: FilledButton(
                    onPressed: () {
                      ref.invalidate(repositoryProvider);
                      ref.invalidate(ledgerProvider);
                    },
                    child: const Text('Try again'),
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
  accounts(
    '/accounts',
    'Accounts',
    Icons.account_balance_wallet_outlined,
    AccountsPage(),
  ),
  budgets('/budgets', 'Budgets', Icons.donut_small_outlined, BudgetsPage()),
  goals('/goals', 'Savings goals', Icons.flag_outlined, GoalsPage()),
  planner('/planner', 'Financial planner', Icons.timeline, PlannerPage()),
  analytics(
    '/analytics',
    'Analytics',
    Icons.insights_outlined,
    AnalyticsPage(),
  ),
  recurring(
    '/recurring',
    'Recurring payments',
    Icons.event_repeat,
    RecurringPage(),
  ),
  debts('/debts', 'Debt manager', Icons.payments_outlined, DebtsPage()),
  investments(
    '/investments',
    'Investments',
    Icons.show_chart,
    InvestmentsPage(),
  ),
  calendar(
    '/calendar',
    'Calendar',
    Icons.calendar_month_outlined,
    CalendarPage(),
  ),
  reports('/reports', 'Reports', Icons.summarize_outlined, ReportsPage()),
  settings('/settings', 'Settings', Icons.tune_outlined, SettingsPage()),
  more('/more', 'More', Icons.grid_view_rounded, MorePage());

  const Destination(this.path, this.label, this.icon, this.page);
  final String path, label;
  final IconData icon;
  final Widget page;

  bool get isPrimary => index <= Destination.budgets.index;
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
    final theme = Theme.of(context);
    void navigate(Destination destination) => context.go(destination.path);
    void add() {
      final snapshot = ref.read(ledgerProvider).value;
      if (snapshot == null) return;
      showEntryEditor(context, ref, snapshot);
    }

    void search() {
      final snapshot = ref.read(ledgerProvider).value;
      if (snapshot == null) return;
      showLedgerSearch(context, snapshot);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): add,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): search,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): search,
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            navigate(Destination.dashboard),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            navigate(Destination.transactions),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            navigate(Destination.budgets),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            navigate(Destination.goals),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: LedgerBackdrop(
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 910;
                  final mobile = [
                    Destination.dashboard,
                    Destination.transactions,
                    Destination.accounts,
                    Destination.budgets,
                    Destination.more,
                  ];
                  final mobileIndex = mobile.indexOf(current);
                  final body = Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          wide ? 28 : 16,
                          16,
                          wide ? 28 : 12,
                          12,
                        ),
                        child: Row(
                          children: [
                            if (!wide) ...[
                              const BrandMark(size: 34),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Text(
                                current.label,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.6,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Search (Ctrl+K)',
                              onPressed: search,
                              icon: const Icon(Icons.search),
                            ),
                            if (wide) ...[
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                onPressed: add,
                                icon: const Icon(Icons.add),
                                label: const Text('Add transaction'),
                              ),
                            ] else
                              IconButton.filled(
                                tooltip: 'Add transaction',
                                onPressed: add,
                                icon: const Icon(Icons.add),
                              ),
                          ],
                        ),
                      ),
                      Expanded(child: child),
                      if (!wide)
                        NavigationBar(
                          height: 64,
                          backgroundColor: theme.colorScheme.surface,
                          selectedIndex: mobileIndex < 0
                              ? mobile.length - 1
                              : mobileIndex,
                          onDestinationSelected: (index) =>
                              navigate(mobile[index]),
                          destinations: [
                            for (final item in mobile)
                              NavigationDestination(
                                icon: Icon(item.icon),
                                label: switch (item) {
                                  Destination.dashboard => 'Home',
                                  Destination.transactions => 'Activity',
                                  _ => item.label,
                                },
                              ),
                          ],
                        ),
                    ],
                  );
                  if (!wide) return body;
                  return Row(
                    children: [
                      SizedBox(
                        width: 224,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
                          child: GlassPanel(
                            blur: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    4,
                                    0,
                                    16,
                                  ),
                                  child: Row(
                                    children: [
                                      const BrandMark(),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Text(
                                          Brand.name,
                                          style: theme.textTheme.titleMedium,
                                          maxLines: 2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: ListView(
                                    children: [
                                      for (final destination
                                          in Destination.values.where(
                                            (item) => item != Destination.more,
                                          ))
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 4,
                                          ),
                                          child: ListTile(
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(13),
                                            ),
                                            leading: Icon(
                                              destination.icon,
                                              size: 20,
                                            ),
                                            title: Text(destination.label),
                                            selected: current == destination,
                                            selectedTileColor: theme
                                                .colorScheme
                                                .primary
                                                .withValues(alpha: .13),
                                            onTap: () => navigate(destination),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 12,
                                    top: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.lock_outline,
                                        size: 15,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Local ledger',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: body),
                    ],
                  );
                },
              ),
            ),
          ),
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
        (item) => !item.isPrimary && item != Destination.more,
      ))
        GlassPanel(
          padding: const EdgeInsets.all(4),
          child: ListTile(
            leading: Icon(item.icon),
            title: Text(item.label),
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
                item.label.toLowerCase().contains(query),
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
              : snapshot.accounts
                    .where((item) => item.name.toLowerCase().contains(query))
                    .take(6);
          final Iterable<LedgerGoal> goals = query.isEmpty
              ? const []
              : snapshot.goals
                    .where((item) => item.name.toLowerCase().contains(query))
                    .take(6);
          return AlertDialog(
            title: const Text('Search GlassLedger'),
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
                    decoration: const InputDecoration(
                      hintText: 'Find a section, account, goal, or transaction',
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
                            subtitle: const Text('Account'),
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
                            subtitle: const Text('Savings goal'),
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
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text('No matching results.'),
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
