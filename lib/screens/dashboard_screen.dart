import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../models/inventory_item.dart';
import 'item_history_screen.dart';

/// شاشة الرصيد: كل صنف مع دخله وخرجه ومتبقيه.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.refreshSignal});

  /// تتغير قيمته بعد حفظ دخول/خروج فيُعاد تحميل الرصيد فوراً.
  final ValueNotifier<int> refreshSignal;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<InventoryItem> _items = [];
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    widget.refreshSignal.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    widget.refreshSignal.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final result = await InventoryDb.instance.getItemsWithBalance(
      _search.isEmpty ? null : _search,
    );
    if (!mounted) return;
    setState(() {
      _items = result;
      _loading = false;
    });
  }

  double get _totalBalance =>
      _items.fold(0, (sum, item) => sum + item.balance);

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.inventory_2_outlined, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'إجمالي المتبقي في المخزون',
                          style: TextStyle(fontSize: 14),
                        ),
                        Text(
                          formatQty(_totalBalance),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${_items.length} صنف',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              hintText: 'ابحث عن صنف…',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _search = value;
              _reload();
            },
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Column(
                children: [
                  Icon(Icons.inbox_outlined, size: 56),
                  SizedBox(height: 12),
                  Text(
                    'لا توجد أصناف بعد.\nابدأ من تبويب «دخول بضاعة» وإضافة صنف جديد.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ..._items.map((item) => _ItemCard(item: item)),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item});

  final InventoryItem item;

  @override
  Widget build(BuildContext context) {
    final low = item.balance <= 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          child: Text(
            item.name.isEmpty ? '؟' : item.name.characters.first,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(
          item.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          'دخول ${formatQty(item.totalIn)} • خروج ${formatQty(item.totalOut)} • ${item.unit}',
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: low
                ? Theme.of(context).colorScheme.errorContainer
                : Theme.of(context).colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${formatQty(item.balance)} ${item.unit}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ItemHistoryScreen(itemId: item.id),
            ),
          );
        },
      ),
    );
  }
}
