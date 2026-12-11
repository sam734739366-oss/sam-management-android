import 'package:flutter/material.dart';

import '../app/session.dart';
import '../db/inventory_db.dart';
import '../models/inventory_item.dart';

/// شاشة المخازن: إضافة وتعديل وحذف بنفس حقول سطح المكتب
/// (كود، اسم، رئيسي/فرعي، موقع، ملاحظة).
class WarehousesScreen extends StatefulWidget {
  const WarehousesScreen({super.key});

  @override
  State<WarehousesScreen> createState() => _WarehousesScreenState();
}

class _WarehousesScreenState extends State<WarehousesScreen> {
  List<Warehouse> _warehouses = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final result = await InventoryDb.instance.getWarehouses();
    if (!mounted) return;
    setState(() {
      _warehouses = result;
      _loading = false;
    });
  }

  Future<void> _showForm([Warehouse? existing]) async {
    final code = TextEditingController(text: existing?.code ?? '');
    final name = TextEditingController(text: existing?.name ?? '');
    final location = TextEditingController(text: existing?.location ?? '');
    final note = TextEditingController(text: existing?.note ?? '');
    var kind = existing?.kind ?? 'main';
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'مخزن جديد' : 'تعديل مخزن'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: code,
                  decoration: const InputDecoration(
                    labelText: 'الكود (اختياري عند الإضافة)',
                  ),
                ),
                TextFormField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'الاسم'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'اكتب اسم المخزن' : null,
                ),
                StatefulBuilder(
                  builder: (context, setDialogState) =>
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: kind,
                        decoration: const InputDecoration(labelText: 'النوع'),
                        items: const [
                          DropdownMenuItem(value: 'main', child: Text('رئيسي')),
                          DropdownMenuItem(value: 'sub', child: Text('فرعي')),
                        ],
                        onChanged: (v) =>
                            setDialogState(() => kind = v ?? 'main'),
                      ),
                ),
                TextFormField(
                  controller: location,
                  decoration: const InputDecoration(labelText: 'الموقع'),
                ),
                TextFormField(
                  controller: note,
                  decoration: const InputDecoration(labelText: 'ملاحظة'),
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
    );
    if (saved != true || !mounted) return;
    try {
      if (existing == null) {
        await InventoryDb.instance.addWarehouse(
          name: name.text,
          code: code.text,
          kind: kind,
          location: location.text,
          note: note.text,
        );
      } else {
        await InventoryDb.instance.updateWarehouse(
          Warehouse(
            id: existing.id,
            uuid: existing.uuid,
            code: code.text,
            name: name.text,
            kind: kind,
            location: location.text,
            note: note.text,
            isActive: existing.isActive,
            updatedAt: existing.updatedAt,
          ),
        );
      }
      await _reload();
    } on FormatException catch (e) {
      if (mounted) _message(e.message);
    } catch (e) {
      if (mounted) _message('حدث خطأ: $e');
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _delete(Warehouse warehouse) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المخزن؟'),
        content: Text('سيتم حذف مخزن «${warehouse.name}».'),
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
    try {
      await InventoryDb.instance.deleteWarehouse(warehouse.id);
      await _reload();
    } on FormatException catch (e) {
      _message(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_warehouses.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Text(
                  'لا توجد مخازن. أضف مخزناً بالزر بالأسفل.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ..._warehouses.map(
                (w) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.warehouse_outlined),
                    title: Text(
                      [if (w.code.isNotEmpty) w.code, w.name].join(' • '),
                    ),
                    subtitle: Text(
                      [
                        w.kindLabel,
                        if (w.location.isNotEmpty) w.location,
                        if (w.note.isNotEmpty) w.note,
                        if (!w.isActive) 'معطل',
                      ].join(' • '),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (SamSession.can('edit'))
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _showForm(w),
                          ),
                        if (SamSession.can('delete'))
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _delete(w),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: SamSession.can('add')
          ? FloatingActionButton.extended(
              onPressed: () => _showForm(),
              icon: const Icon(Icons.add),
              label: const Text('مخزن جديد'),
            )
          : null,
    );
  }
}
