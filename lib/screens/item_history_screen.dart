import 'package:flutter/material.dart';

import '../app/session.dart';
import '../db/inventory_db.dart';
import '../models/inventory_item.dart';

/// سجل حركات صنف واحد، مع حذف الصنف نهائياً عند الحاجة.
class ItemHistoryScreen extends StatefulWidget {
  const ItemHistoryScreen({super.key, required this.itemId});

  final int itemId;

  @override
  State<ItemHistoryScreen> createState() => _ItemHistoryScreenState();
}

class _ItemHistoryScreenState extends State<ItemHistoryScreen> {
  InventoryItem? _item;
  List<StockMovement> _movements = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final item = await InventoryDb.instance.getItem(widget.itemId);
    final movements = await InventoryDb.instance.getMovements(widget.itemId);
    if (!mounted) return;
    setState(() {
      _item = item;
      _movements = movements;
      _loading = false;
    });
  }

  Future<void> _deleteItem() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الصنف؟'),
        content: Text(
          'سيتم حذف «${_item?.name}» وكل حركاته نهائياً من الجهاز.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await InventoryDb.instance.deleteItem(widget.itemId);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    return Scaffold(
      appBar: AppBar(
        title: Text(item?.name ?? 'تفاصيل الصنف'),
        actions: [
          if (item != null && SamSession.can('delete'))
            IconButton(
              tooltip: 'حذف الصنف',
              onPressed: _deleteItem,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : item == null
              ? const Center(child: Text('الصنف غير موجود'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      'المتبقي: ${formatQty(item.balance)} ${item.unit}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'دخول ${formatQty(item.totalIn)} • خروج ${formatQty(item.totalOut)}'
                      '${item.defectBalance != 0 ? ' • متبقي تالف ${formatQty(item.defectBalance)}' : ''}',
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'سجل الحركات',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_movements.isEmpty)
                      const Text('لا توجد حركات لهذا الصنف بعد.')
                    else
                      ..._movements.map(
                        (m) => ListTile(
                          leading: Icon(
                            m.isIn
                                ? Icons.arrow_downward
                                : Icons.arrow_upward,
                            color: m.isIn ? Colors.green : Colors.red,
                          ),
                          title: Text(
                            '${m.isIn ? 'دخول' : 'خروج'} ${formatQty(m.quantity)} ${item.unit}'
                            '${m.isDefect ? ' (تالف)' : ''}',
                          ),
                          subtitle: Text(
                            [
                              m.date,
                              if (m.warehouseName.isNotEmpty) m.warehouseName,
                              if (m.cartonQty > 0)
                                '${formatQty(m.cartonQty)} كرتون',
                              if (m.bagQty > 0) '${formatQty(m.bagQty)} كيس',
                              if (m.note.isNotEmpty) m.note,
                            ].join(' • '),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
