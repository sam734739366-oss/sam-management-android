import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../models/inventory_item.dart';
import 'item_history_screen.dart';

/// شاشة الرصيد: كل صنف مع دخله وخرجه ومتبقيه، مع فلتر مخزن اختياري.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.refreshSignal});

  /// تتغير قيمته بعد حفظ دخول/خروج أو مزامنة فيُعاد تحميل الرصيد فوراً.
  final ValueNotifier<int> refreshSignal;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<InventoryItem> _items = [];
  List<Warehouse> _warehouses = [];
  int? _warehouseId;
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
    final warehouses = await InventoryDb.instance.getWarehouses();
    final result = await InventoryDb.instance.getItemsWithBalance(
      _search.isEmpty ? null : _search,
      _warehouseId,
    );
    if (!mounted) return;
    setState(() {
      _warehouses = warehouses;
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
                        Text(
                          _warehouseId == null
                              ? 'إجمالي المتبقي في كل المخازن'
                              : 'المتبقي في المخزن المختار',
                          style: const TextStyle(fontSize: 14),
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
              hintText: 'ابحث بالاسم أو الكود…',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _search = value;
              _reload();
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int?>(
            initialValue: _warehouseId,
            decoration: const InputDecoration(
              labelText: 'المخزن',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('كل المخازن'),
              ),
              ..._warehouses.map(
                (w) => DropdownMenuItem<int?>(
                  value: w.id,
                  child: Text('${w.name} (${w.code})'),
                ),
              ),
            ],
            onChanged: (value) {
              setState(() => _warehouseId = value);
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
                    'لا توجد أصناف بعد.\nابدأ من تبويب «دخول» وإضافة صنف جديد.',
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
          [if (item.code.isNotEmpty) item.code, item.name].join(' • '),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            'دخول ${formatQty(item.totalIn)}',
            'خروج ${formatQty(item.totalOut)}',
            item.unit,
            if (item.defectBalance > 0)
              'تالف متبقي ${formatQty(item.defectBalance)}',
          ].join(' • '),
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
