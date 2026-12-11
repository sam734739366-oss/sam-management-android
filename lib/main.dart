import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app/app_theme.dart';
import 'app/session.dart';
import 'models/inventory_item.dart';
import 'screens/daily_report_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/documents_screen.dart';
import 'screens/fiscal_screen.dart';
import 'screens/items_screen.dart';
import 'screens/login_screen.dart';
import 'screens/parties_screen.dart';
import 'screens/production_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/smart_reports_screen.dart';
import 'screens/sync_screen.dart';
import 'screens/templates_screen.dart';
import 'screens/update_dialog.dart';
import 'screens/warehouses_screen.dart';
import 'sync/sync_service.dart';

void main() {
  runApp(const WarehouseApp());
}

/// تطبيق SAM Management System — أندرويد، نفس قاعدة sam.db ومستخدمي سطح المكتب.
class WarehouseApp extends StatelessWidget {
  const WarehouseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SAM Management System',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildSamTheme(),
      builder: (context, child) {
        // نمنع تكبير خط النظام من كسر الحقول والأشرطة (يبقى حتى 120%).
        final media = MediaQuery.of(context);
        final scale = media.textScaler.clamp(
          minScaleFactor: 0.9,
          maxScaleFactor: 1.2,
        );
        return MediaQuery(
          data: media.copyWith(textScaler: scale),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SamUser?>(
      valueListenable: SamSession.current,
      builder: (context, user, _) {
        if (user == null) return const LoginScreen();
        return _HomeShell(key: ValueKey(user.id));
      },
    );
  }
}

class _ScreenEntry {
  const _ScreenEntry({
    required this.key,
    required this.title,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String key;
  final String title;
  final IconData icon;
  final IconData selectedIcon;
  final Widget Function(ValueNotifier<int> refresh) builder;
}

class _HomeShell extends StatefulWidget {
  const _HomeShell({super.key});

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _index = 0;

  /// بعد حفظ أي مستند تزيد القيمة فيتحدث الرصيد ولوحة التحكم تلقائياً.
  final ValueNotifier<int> _refreshSignal = ValueNotifier<int>(0);

  Timer? _autoSyncTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _autoSyncRunning = false;
  DateTime? _lastAutoSyncAttempt;

  @override
  void initState() {
    super.initState();
    _restartAutoSync();
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    _connectivitySub?.cancel();
    _refreshSignal.dispose();
    super.dispose();
  }

  void _onChanged() => _refreshSignal.value++;

  List<_ScreenEntry> get _entries {
    final all = [
      _ScreenEntry(
        key: 'dashboard',
        title: 'لوحة التحكم',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
        builder: (refresh) => DashboardScreen(refreshSignal: refresh),
      ),
      _ScreenEntry(
        key: 'transactions',
        title: 'العمليات والمستندات',
        icon: Icons.description_outlined,
        selectedIcon: Icons.description,
        builder: (_) => const DocumentsScreen(),
      ),
      _ScreenEntry(
        key: 'items',
        title: 'الأصناف',
        icon: Icons.category_outlined,
        selectedIcon: Icons.category,
        builder: (_) => const ItemsScreen(),
      ),
      _ScreenEntry(
        key: 'warehouses',
        title: 'المخازن',
        icon: Icons.warehouse_outlined,
        selectedIcon: Icons.warehouse,
        builder: (_) => const WarehousesScreen(),
      ),
      _ScreenEntry(
        key: 'parties',
        title: 'العملاء والموردون',
        icon: Icons.people_outline,
        selectedIcon: Icons.people,
        builder: (_) => const PartiesScreen(),
      ),
      _ScreenEntry(
        key: 'production',
        title: 'الإنتاج',
        icon: Icons.precision_manufacturing_outlined,
        selectedIcon: Icons.precision_manufacturing,
        builder: (_) => const ProductionScreen(),
      ),
      _ScreenEntry(
        key: 'daily',
        title: 'التقرير اليومي',
        icon: Icons.today_outlined,
        selectedIcon: Icons.today,
        builder: (_) => const DailyReportScreen(),
      ),
      _ScreenEntry(
        key: 'reports',
        title: 'التقارير',
        icon: Icons.assessment_outlined,
        selectedIcon: Icons.assessment,
        builder: (_) => const ReportsScreen(),
      ),
      _ScreenEntry(
        key: 'smart_reports',
        title: 'التقارير الذكية',
        icon: Icons.insights_outlined,
        selectedIcon: Icons.insights,
        builder: (_) => const SmartReportsScreen(),
      ),
      _ScreenEntry(
        key: 'templates',
        title: 'قوالب الطباعة',
        icon: Icons.table_chart_outlined,
        selectedIcon: Icons.table_chart,
        builder: (_) => const TemplatesScreen(),
      ),
      _ScreenEntry(
        key: 'fiscal',
        title: 'السنوات المالية',
        icon: Icons.calendar_month_outlined,
        selectedIcon: Icons.calendar_month,
        builder: (_) => const FiscalScreen(),
      ),
      _ScreenEntry(
        key: 'settings',
        title: 'الإعدادات',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        builder: (_) => const SettingsScreen(),
      ),
      _ScreenEntry(
        key: 'sync',
        title: 'المزامنة والنسخ الاحتياطي',
        icon: Icons.cloud_sync_outlined,
        selectedIcon: Icons.cloud_sync,
        builder: (_) => SyncScreen(
          onChanged: _onChanged,
          onAutoSyncChanged: _restartAutoSync,
        ),
      ),
    ];
    return [
      for (final entry in all)
        if (entry.key == 'sync' ||
            (entry.key == 'smart_reports' && SamSession.canView('reports')) ||
            SamSession.canView(entry.key))
          entry,
    ];
  }

  Future<void> _restartAutoSync() async {
    _autoSyncTimer?.cancel();
    await _connectivitySub?.cancel();
    _autoSyncTimer = null;
    _connectivitySub = null;
    final settings = await AutoSyncPrefs.load();
    if (!mounted || !settings.enabled) return;
    final minutes = settings.intervalMinutes < 5 ? 5 : settings.intervalMinutes;
    _autoSyncTimer = Timer.periodic(
      Duration(minutes: minutes),
      (_) => _maybeAutoSync(),
    );
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online) _maybeAutoSync();
    });
  }

  Future<void> _maybeAutoSync() async {
    if (_autoSyncRunning) return;
    if (!await SyncService.instance.isDriveConfigured()) return;
    final last = _lastAutoSyncAttempt;
    if (last != null && DateTime.now().difference(last).inSeconds < 60) {
      return;
    }
    final settings = await AutoSyncPrefs.load();
    if (!settings.enabled) return;
    _lastAutoSyncAttempt = DateTime.now();
    _autoSyncRunning = true;
    try {
      await SyncService.instance.syncWithDrive(interactive: false);
      _refreshSignal.value++;
    } catch (_) {
      // المزامنة التلقائية صامتة: تُعاد المحاولة في الدورة أو عند الاتصال التالي.
    } finally {
      _autoSyncRunning = false;
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (confirmed == true) await SamSession.logout();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    if (_index >= entries.length) _index = 0;
    final current = entries[_index];
    final user = SamSession.user;

    // الشاشات التي تبني AppBar خاصاً بها لا تحتاج شريطاً علوياً مكرراً.
    const ownAppBarKeys = {
      'transactions',
      'parties',
      'production',
      'daily',
      'reports',
      'smart_reports',
      'templates',
      'fiscal',
      'settings',
    };
    final showShellAppBar = !ownAppBarKeys.contains(current.key);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        key: _scaffoldKey,
        appBar: showShellAppBar
            ? AppBar(
                title: Text(current.title),
                actions: [
                  IconButton(
                    tooltip: 'فحص التحديثات',
                    onPressed: () => UpdateDialog.open(context),
                    icon: const Icon(Icons.system_update_alt),
                  ),
                  IconButton(
                    tooltip: 'تحديث',
                    onPressed: _onChanged,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              )
            : null,
        drawer: Drawer(
          child: SafeArea(
            child: Column(
              children: [
                UserAccountsDrawerHeader(
                  accountName: Text(user?.displayName ?? ''),
                  accountEmail: Text(
                    user?.isAdmin == true ? 'مدير النظام' : 'مستخدم',
                  ),
                  currentAccountPicture: const CircleAvatar(
                    child: Icon(Icons.inventory_2, size: 32),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      for (var i = 0; i < entries.length; i++)
                        ListTile(
                          leading: Icon(
                            i == _index
                                ? entries[i].selectedIcon
                                : entries[i].icon,
                          ),
                          title: Text(entries[i].title),
                          selected: i == _index,
                          onTap: () {
                            Navigator.pop(context);
                            setState(() => _index = i);
                          },
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.system_update_alt),
                  title: const Text('فحص التحديثات'),
                  onTap: () {
                    Navigator.pop(context);
                    UpdateDialog.open(this.context);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('تسجيل الخروج'),
                  onTap: () {
                    Navigator.pop(context);
                    _logout();
                  },
                ),
              ],
            ),
          ),
        ),
        body: IndexedStack(
          index: _index,
          children: [
            for (final entry in entries) entry.builder(_refreshSignal),
          ],
        ),
        bottomNavigationBar: Builder(
          builder: (context) {
            const pinnedKeys = [
              'dashboard',
              'transactions',
              'items',
              'reports',
            ];
            final currentKey = current.key;
            final pinnedPos = pinnedKeys.indexOf(currentKey);
            final selectedNav = pinnedPos >= 0 ? pinnedPos : 4;
            return NavigationBar(
              selectedIndex: selectedNav,
              onDestinationSelected: (value) {
                if (value == 4) {
                  _scaffoldKey.currentState?.openDrawer();
                  return;
                }
                final targetIndex = entries.indexWhere(
                  (e) => e.key == pinnedKeys[value],
                );
                if (targetIndex >= 0) {
                  setState(() => _index = targetIndex);
                } else {
                  _scaffoldKey.currentState?.openDrawer();
                }
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'الرئيسية',
                ),
                NavigationDestination(
                  icon: Icon(Icons.description_outlined),
                  selectedIcon: Icon(Icons.description),
                  label: 'العمليات',
                ),
                NavigationDestination(
                  icon: Icon(Icons.category_outlined),
                  selectedIcon: Icon(Icons.category),
                  label: 'الأصناف',
                ),
                NavigationDestination(
                  icon: Icon(Icons.assessment_outlined),
                  selectedIcon: Icon(Icons.assessment),
                  label: 'التقارير',
                ),
                NavigationDestination(
                  icon: Icon(Icons.menu),
                  selectedIcon: Icon(Icons.menu),
                  label: 'المزيد',
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
