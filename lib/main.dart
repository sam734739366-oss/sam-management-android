import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'sync/sync_service.dart';

import 'screens/dashboard_screen.dart';
import 'screens/items_screen.dart';
import 'screens/movement_screen.dart';
import 'screens/sync_screen.dart';
import 'screens/warehouses_screen.dart';

void main() {
  runApp(const WarehouseApp());
}

/// تطبيق مخازن MVP: دخول بضاعة، خروج بضاعة، وحساب المتبقي.
class WarehouseApp extends StatelessWidget {
  const WarehouseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'المخزون',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00695C)),
        useMaterial3: true,
      ),
      home: const _HomeShell(),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell();

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  int _index = 0;

  /// بعد حفظ أي دخول/خروج تزيد القيمة فيتحدث الرصيد تلقائياً.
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

  void _onMovementSaved() => _refreshSignal.value++;

  /// إعادة تشغيل المزامنة التلقائية حسب الإعدادات المحفوظة:
  /// مؤقت دوري أثناء فتح التطبيق + محاولة فورية عند عودة الاتصال.
  /// لا تعمل فعلياً إلا مع حساب Google مسجل سابقاً وDrive مهيأ.
  Future<void> _restartAutoSync() async {
    _autoSyncTimer?.cancel();
    await _connectivitySub?.cancel();
    _autoSyncTimer = null;
    _connectivitySub = null;
    final settings = await AutoSyncPrefs.load();
    if (!mounted || !settings.enabled) return;
    final minutes = settings.intervalMinutes < 5
        ? 5
        : settings.intervalMinutes;
    _autoSyncTimer =
        Timer.periodic(Duration(minutes: minutes), (_) => _maybeAutoSync());
    _connectivitySub = Connectivity()
        .onConnectivityChanged
        .listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online) _maybeAutoSync();
    });
  }

  Future<void> _maybeAutoSync() async {
    if (_autoSyncRunning || !SyncService.instance.driveConfigured) return;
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

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('إدارة المخزون')),
        body: IndexedStack(
          index: _index,
          children: [
            DashboardScreen(refreshSignal: _refreshSignal),
            MovementScreen(isIn: true, onSaved: _onMovementSaved),
            MovementScreen(isIn: false, onSaved: _onMovementSaved),
            const ItemsScreen(),
            const WarehousesScreen(),
            SyncScreen(
              onChanged: _onMovementSaved,
              onAutoSyncChanged: _restartAutoSync,
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'الرصيد',
            ),
            NavigationDestination(
              icon: Icon(Icons.login_outlined),
              selectedIcon: Icon(Icons.login),
              label: 'دخول',
            ),
            NavigationDestination(
              icon: Icon(Icons.logout_outlined),
              selectedIcon: Icon(Icons.logout),
              label: 'خروج',
            ),
            NavigationDestination(
              icon: Icon(Icons.category_outlined),
              selectedIcon: Icon(Icons.category),
              label: 'الأصناف',
            ),
            NavigationDestination(
              icon: Icon(Icons.warehouse_outlined),
              selectedIcon: Icon(Icons.warehouse),
              label: 'المخازن',
            ),
            NavigationDestination(
              icon: Icon(Icons.cloud_sync_outlined),
              selectedIcon: Icon(Icons.cloud_sync),
              label: 'المزامنة',
            ),
          ],
        ),
      ),
    );
  }
}
