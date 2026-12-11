import 'package:flutter/material.dart';

import '../app/session.dart';
import '../db/inventory_db.dart';
import 'documents_screen.dart';

/// مركز الإنتاج: صرف الخام، استلام الإنتاج، دفعات النفخ للغير،
/// أرشيف الإنتاج، وهوالك النفخ.
class ProductionScreen extends StatelessWidget {
  const ProductionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الإنتاج والنفخ للغير'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'صرف خام', icon: Icon(Icons.outbox_outlined)),
              Tab(
                text: 'استلام إنتاج',
                icon: Icon(Icons.precision_manufacturing_outlined),
              ),
              Tab(
                text: 'دفعات العملاء',
                icon: Icon(Icons.local_shipping_outlined),
              ),
              Tab(text: 'الأرشيف', icon: Icon(Icons.archive_outlined)),
              Tab(text: 'الهوالك', icon: Icon(Icons.delete_sweep_outlined)),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            DocumentsScreen(
              fixedKind: 'prod_issue',
              showKindPicker: false,
              showAppBar: false,
            ),
            DocumentsScreen(
              fixedKind: 'prod_receipt',
              showKindPicker: false,
              showAppBar: false,
            ),
            TollingTab(),
            ArchiveTab(),
            ScrapTab(),
          ],
        ),
      ),
    );
  }
}

class TollingTab extends StatefulWidget {
  const TollingTab({super.key});

  @override
  State<TollingTab> createState() => _TollingTabState();
}

class _TollingTabState extends State<TollingTab> {
  List<Map<String, Object?>> _orders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final orders = await InventoryDb.instance.listTolling();
    if (!mounted) return;
    setState(() {
      _orders = orders;
      _loading = false;
    });
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'delivered':
        return 'مُسلَّم بالكامل';
      case 'ready':
        return 'جاهز للتسليم';
      case 'in-production':
        return 'قيد النفخ';
      default:
        return 'مستلم';
    }
  }

  Future<void> _showForm([Map<String, Object?>? existing]) async {
    final warehouses = await InventoryDb.instance.getAllWarehouses();
    final items = await InventoryDb.instance.getItemsWithBalance();
    final parties = await InventoryDb.instance.getParties(type: 'customer');
    if (!mounted) return;
    final date = TextEditingController(
      text:
          '${existing?['doc_date'] ?? DateTime.now().toIso8601String().substring(0, 10)}',
    );
    final pieces = TextEditingController(
      text: '${existing?['pieces_in'] ?? ''}'.trim(),
    );
    final bags = TextEditingController(
      text: '${existing?['bags_in'] ?? ''}'.trim(),
    );
    final note = TextEditingController(
      text: '${existing?['note'] ?? ''}'.trim(),
    );
    int? partyId = (existing?['party_id'] as num?)?.toInt();
    int? itemId = (existing?['raw_item_id'] as num?)?.toInt();
    int? warehouseId =
        (existing?['warehouse_id'] as num?)?.toInt() ??
        (warehouses.isNotEmpty ? warehouses.first.id : null);
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? 'دفعة خام عميل جديدة'
                : 'تعديل دفعة ${existing['doc_no']}',
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: partyId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'العميل (صاحب الخامة) *',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final party in parties)
                        DropdownMenuItem(
                          value: party.id,
                          child: Text(party.name),
                        ),
                    ],
                    onChanged: (v) => setDialogState(() => partyId = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: itemId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المادة الخام *',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final item in items)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            '${item.code} — ${item.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setDialogState(() => itemId = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: warehouseId,
                    decoration: const InputDecoration(
                      labelText: 'المخزن *',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final wh in warehouses)
                        DropdownMenuItem(value: wh.id, child: Text(wh.name)),
                    ],
                    onChanged: (v) => setDialogState(() => warehouseId = v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: pieces,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'عدد الحبات *',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) =>
                              (int.tryParse(v?.trim() ?? '') ?? 0) <= 0
                              ? 'أدخل عدداً'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: bags,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'الأكياس',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: date,
                    readOnly: true,
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate:
                            DateTime.tryParse(date.text) ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        date.text = picked.toIso8601String().substring(0, 10);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'التاريخ',
                      border: OutlineInputBorder(),
                      suffixIcon: Icon(Icons.event),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: note,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                if (partyId == null || itemId == null || warehouseId == null) {
                  return;
                }
                Navigator.pop(context, true);
              },
              child: Text(existing == null ? 'استلام الدفعة' : 'حفظ'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    try {
      await InventoryDb.instance.saveTolling(
        id: (existing?['id'] as num?)?.toInt(),
        partyId: partyId!,
        rawItemId: itemId!,
        warehouseId: warehouseId!,
        piecesIn: int.tryParse(pieces.text.trim()) ?? 0,
        bagsIn: int.tryParse(bags.text.trim()) ?? 0,
        date: date.text,
        note: note.text,
      );
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _delete(Map<String, Object?> order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الدفعة؟'),
        content: Text(
          'تُحذف دفعة ${order['doc_no']} فقط بعد حذف كل المستندات المرتبطة بها.',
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
    if (confirmed != true) return;
    try {
      await InventoryDb.instance.deleteTolling((order['id'] as num).toInt());
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _orders.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'لا توجد دفعات عملاء.\nسجّل استلام الخام من عميل ليبدأ النفخ.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                itemCount: _orders.length,
                itemBuilder: (context, index) {
                  final order = _orders[index];
                  final status = '${order['status'] ?? 'received'}';
                  final remaining = order['remaining'] ?? 0;
                  final toDeliver = order['toDeliver'] ?? 0;
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.local_shipping_outlined),
                      ),
                      title: Text('${order['doc_no']} — ${order['partyName']}'),
                      subtitle: Text(
                        [
                          '${order['doc_date']}',
                          '${order['rawName']}',
                          'مستلم: ${order['pieces_in']}',
                          'متبقٍ خام: $remaining',
                          'جاهز: $toDeliver',
                          _statusLabel(status),
                        ].join(' • '),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _showForm(order);
                          } else {
                            _delete(order);
                          }
                        },
                        itemBuilder: (context) => [
                          if (SamSession.can('edit'))
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('تعديل'),
                            ),
                          if (SamSession.can('delete'))
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('حذف'),
                            ),
                        ],
                      ),
                      onTap: () => _showForm(order),
                    ),
                  );
                },
              ),
            ),
      floatingActionButton: SamSession.can('add')
          ? FloatingActionButton.extended(
              onPressed: () => _showForm(),
              icon: const Icon(Icons.add),
              label: const Text('استلام خام عميل'),
            )
          : null,
    );
  }
}

class ArchiveTab extends StatefulWidget {
  const ArchiveTab({super.key});

  @override
  State<ArchiveTab> createState() => _ArchiveTabState();
}

class _ArchiveTabState extends State<ArchiveTab> {
  List<Map<String, Object?>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final rows = await InventoryDb.instance.listArchive();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  Future<void> _showForm([Map<String, Object?>? existing]) async {
    final items = await InventoryDb.instance.getItemsWithBalance();
    if (!mounted) return;
    final date = TextEditingController(
      text:
          '${existing?['doc_date'] ?? DateTime.now().toIso8601String().substring(0, 10)}',
    );
    final shift = TextEditingController(text: '${existing?['shift'] ?? ''}');
    final machine = TextEditingController(
      text: '${existing?['machine'] ?? ''}',
    );
    final cartons = TextEditingController(
      text: '${existing?['cartons'] ?? ''}'.trim(),
    );
    final bags = TextEditingController(
      text: '${existing?['bags'] ?? ''}'.trim(),
    );
    final good = TextEditingController(
      text: '${existing?['good'] ?? ''}'.trim(),
    );
    final defect = TextEditingController(
      text: '${existing?['defect'] ?? ''}'.trim(),
    );
    final pieces = TextEditingController(
      text: '${existing?['pieces'] ?? ''}'.trim(),
    );
    final note = TextEditingController(
      text: '${existing?['note'] ?? ''}'.trim(),
    );
    int? rawId = (existing?['raw_item_id'] as num?)?.toInt();
    int? productId = (existing?['product_item_id'] as num?)?.toInt();
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'سجل إنتاج جديد' : 'تعديل ${existing['doc_no']}',
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int?>(
                    initialValue: rawId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المادة الخام',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('بدون'),
                      ),
                      for (final item in items)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            '${item.code} — ${item.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setDialogState(() => rawId = v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    initialValue: productId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المنتج التام',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('بدون'),
                      ),
                      for (final item in items)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            '${item.code} — ${item.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setDialogState(() => productId = v),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: shift,
                          decoration: const InputDecoration(
                            labelText: 'الوردية',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: machine,
                          decoration: const InputDecoration(
                            labelText: 'الماكينة',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: cartons,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'كراتين',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: bags,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'أكياس',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: good,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'سليم',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: defect,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'تالف',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: pieces,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'قطع',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: date,
                    readOnly: true,
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate:
                            DateTime.tryParse(date.text) ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        date.text = picked.toIso8601String().substring(0, 10);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'التاريخ',
                      border: OutlineInputBorder(),
                      suffixIcon: Icon(Icons.event),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: note,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(context, true);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    try {
      await InventoryDb.instance.saveArchive({
        'id': (existing?['id'] as num?)?.toInt(),
        'doc_date': date.text,
        'shift': shift.text,
        'machine': machine.text,
        'raw_item_id': rawId,
        'product_item_id': productId,
        'cartons': int.tryParse(cartons.text.trim()) ?? 0,
        'bags': int.tryParse(bags.text.trim()) ?? 0,
        'good': int.tryParse(good.text.trim()) ?? 0,
        'defect': int.tryParse(defect.text.trim()) ?? 0,
        'pieces': int.tryParse(pieces.text.trim()) ?? 0,
        'note': note.text,
      });
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف السجل؟'),
        content: Text('سيُحذف سجل ${row['doc_no']} من الأرشيف.'),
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
    if (confirmed != true) return;
    await InventoryDb.instance.deleteArchive((row['id'] as num).toInt());
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _rows.isEmpty
          ? const Center(child: Text('لا توجد سجلات إنتاج في الأرشيف.'))
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                itemCount: _rows.length,
                itemBuilder: (context, index) {
                  final row = _rows[index];
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.archive_outlined),
                      ),
                      title: Text('${row['doc_no']} — ${row['doc_date']}'),
                      subtitle: Text(
                        [
                          if ('${row['rawName'] ?? ''}'.isNotEmpty)
                            'خام: ${row['rawName']}',
                          if ('${row['productName'] ?? ''}'.isNotEmpty)
                            'منتج: ${row['productName']}',
                          'سليم: ${row['good']}',
                          'تالف: ${row['defect']}',
                          if ('${row['shift'] ?? ''}'.isNotEmpty)
                            'وردية ${row['shift']}',
                          if ('${row['machine'] ?? ''}'.isNotEmpty)
                            'ماكينة ${row['machine']}',
                        ].join(' • '),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _showForm(row);
                          } else {
                            _delete(row);
                          }
                        },
                        itemBuilder: (context) => [
                          if (SamSession.can('edit'))
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('تعديل'),
                            ),
                          if (SamSession.can('delete'))
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('حذف'),
                            ),
                        ],
                      ),
                      onTap: () => _showForm(row),
                    ),
                  );
                },
              ),
            ),
      floatingActionButton: SamSession.can('add')
          ? FloatingActionButton.extended(
              onPressed: () => _showForm(),
              icon: const Icon(Icons.add),
              label: const Text('سجل إنتاج'),
            )
          : null,
    );
  }
}

class ScrapTab extends StatefulWidget {
  const ScrapTab({super.key});

  @override
  State<ScrapTab> createState() => _ScrapTabState();
}

class _ScrapTabState extends State<ScrapTab> {
  List<Map<String, Object?>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final rows = await InventoryDb.instance.listScrap();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _rows.isEmpty
          ? const Center(
              child: Text(
                'لا توجد هوالك مسجلة.\nتُسجَّل تلقائياً من سطور التالف في استلام إنتاج النفخ للغير.',
              ),
            )
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _rows.length,
                itemBuilder: (context, index) {
                  final row = _rows[index];
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.delete_sweep_outlined),
                      ),
                      title: Text(
                        '${row['doc_no'] ?? ''} — ${row['itemName'] ?? ''}',
                      ),
                      subtitle: Text(
                        [
                          '${row['created_at'] ?? ''}',
                          '${row['partyName'] ?? ''}',
                          '${row['warehouseName'] ?? ''}',
                          'القطع: ${row['pieces']}',
                          '${row['note'] ?? ''}',
                        ].join(' • '),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
