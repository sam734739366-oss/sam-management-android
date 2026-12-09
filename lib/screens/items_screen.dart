import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../models/inventory_item.dart';

/// شاشة الأصناف: إضافة وتعديل وحذف بالحقول الأساسية في سطح المكتب
/// (كود، اسم، وحدة أساسية، تصنيف، قطع/كرتون، قطع/كيس).
class ItemsScreen extends StatefulWidget {
  const ItemsScreen({super.key});

  @override
  State<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends State<ItemsScreen> {
  List<InventoryItem> _items = [];
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final result = await InventoryDb.instance
        .getItemsWithBalance(_search.isEmpty ? null : _search);
    if (!mounted) return;
    setState(() {
      _items = result;
      _loading = false;
    });
  }

  Future<void> _showForm([InventoryItem? existing]) async {
    final code = TextEditingController(text: existing?.code ?? '');
    final name = TextEditingController(text: existing?.name ?? '');
    final unit = TextEditingController(text: existing?.unit ?? 'قطعة');
    final category = TextEditingController(text: existing?.category ?? '');
    final ppCarton =
        TextEditingController(text: existing?.piecesPerCarton.toString() ?? '');
    final ppBag =
        TextEditingController(text: existing?.piecesPerBag.toString() ?? '');
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'صنف جديد' : 'تعديل صنف'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: code,
                decoration: const InputDecoration(
                    labelText: 'الكود (اختياري عند الإضافة)'),
              ),
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'الاسم'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'اكتب اسم الصنف' : null,
              ),
              TextFormField(
                controller: unit,
                decoration: const InputDecoration(labelText: 'الوحدة الأساسية'),
              ),
              TextFormField(
                controller: category,
                decoration: const InputDecoration(labelText: 'التصنيف'),
              ),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: ppCarton,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'قطع/كرتون'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: ppBag,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'قطع/كيس'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(context, true);
              },
              child: const Text('حفظ')),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    try {
      if (existing == null) {
        await InventoryDb.instance.addItem(
          name: name.text,
          unit: unit.text,
          code: code.text,
          category: category.text,
          piecesPerCarton: int.tryParse(ppCarton.text.trim()) ?? 0,
          piecesPerBag: int.tryParse(ppBag.text.trim()) ?? 0,
        );
      } else {
        await InventoryDb.instance.updateItem(InventoryItem(
          id: existing.id,
          uuid: existing.uuid,
          code: code.text,
          name: name.text,
          unit: unit.text,
          category: category.text,
          piecesPerCarton: int.tryParse(ppCarton.text.trim()) ?? 0,
          piecesPerBag: int.tryParse(ppBag.text.trim()) ?? 0,
          totalIn: existing.totalIn,
          totalOut: existing.totalOut,
          createdAt: existing.createdAt,
        ));
      }
      await _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('حدث خطأ: $e')));
      }
    }
  }

  Future<void> _delete(InventoryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الصنف؟'),
        content: Text(
            'سيتم حذف «${item.name}» وكل حركاته في كل المخازن نهائياً.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await InventoryDb.instance.deleteItem(item.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: 'ابحث بالاسم أو الكود…',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) {
                _search = v;
                _reload();
              },
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Text('لا توجد أصناف. أضف صنفاً بالزر بالأسفل.',
                    textAlign: TextAlign.center),
              )
            else
              ..._items.map((item) => Card(
                    child: ListTile(
                      leading: CircleAvatar(
                          child: Text(item.name.characters.first)),
                      title: Text(
                          [if (item.code.isNotEmpty) item.code, item.name]
                              .join(' • ')),
                      subtitle: Text([
                        'الوحدة: ${item.unit}',
                        if (item.category.isNotEmpty) item.category,
                        if (item.piecesPerCarton > 0)
                          'كرتون = ${item.piecesPerCarton} قطعة',
                        if (item.piecesPerBag > 0)
                          'كيس = ${item.piecesPerBag} قطعة',
                        'المتبقي الجيد: ${formatQty(item.balance)}',
                      ].join(' • ')),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _showForm(item),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(item),
                        ),
                      ]),
                    ),
                  )),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showForm(),
        icon: const Icon(Icons.add),
        label: const Text('صنف جديد'),
      ),
    );
  }
}
