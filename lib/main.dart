import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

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

  @override
  void dispose() {
    _refreshSignal.dispose();
    super.dispose();
  }

  void _onMovementSaved() => _refreshSignal.value++;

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
            SyncScreen(onChanged: _onMovementSaved),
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
