import 'package:flutter/material.dart';

import '../app/session.dart';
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
    final result = await InventoryDb.instance.getItemsWithBalance(
      _search.isEmpty ? null : _search,
    );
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
    final ppCarton = TextEditingController(
      text: existing?.piecesPerCarton.toString() ?? '',
    );
    final ppBag = TextEditingController(
      text: existing?.piecesPerBag.toString() ?? '',
    );
    final unitLabel = TextEditingController(text: existing?.unitLabel ?? '');
    final unitPieces = TextEditingController(
      text: existing?.unitPieces.toString() ?? '',
    );
    final minGood = TextEditingController(
      text: existing?.minGoodAlert.toString() ?? '',
    );
    final maxDefect = TextEditingController(
      text: existing?.maxDefectAlert.toString() ?? '',
    );
    var isActive = existing?.isActive ?? true;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'صنف جديد' : 'تعديل صنف'),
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
                      v == null || v.trim().isEmpty ? 'اكتب اسم الصنف' : null,
                ),
                TextFormField(
                  controller: unit,
                  decoration: const InputDecoration(
                    labelText: 'الوحدة الأساسية',
                  ),
                ),
                TextFormField(
                  controller: category,
                  decoration: const InputDecoration(labelText: 'التصنيف'),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: ppCarton,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'قطع/كرتون',
                        ),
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
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: unitLabel,
                        decoration: const InputDecoration(
                          labelText: 'اسم الوحدة (اختياري)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: unitPieces,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'قطع/وحدة',
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: minGood,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'حد تنبيه الجيد',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: maxDefect,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'حد تنبيه التالف',
                        ),
                      ),
                    ),
                  ],
                ),
                StatefulBuilder(
                  builder: (context, setDialogState) => SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isActive,
                    title: const Text('صنف نشط'),
                    onChanged: (v) => setDialogState(() => isActive = v),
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
          unitLabel: unitLabel.text,
          unitPieces: int.tryParse(unitPieces.text.trim()) ?? 0,
          minGoodAlert: int.tryParse(minGood.text.trim()) ?? 0,
          maxDefectAlert: int.tryParse(maxDefect.text.trim()) ?? 0,
          isActive: isActive,
        );
      } else {
        await InventoryDb.instance.updateItem(
          InventoryItem(
            id: existing.id,
            uuid: existing.uuid,
            code: code.text,
            name: name.text,
            unit: unit.text,
            category: category.text,
            piecesPerCarton: int.tryParse(ppCarton.text.trim()) ?? 0,
            piecesPerBag: int.tryParse(ppBag.text.trim()) ?? 0,
            unitLabel: unitLabel.text,
            unitPieces: int.tryParse(unitPieces.text.trim()) ?? 0,
            minGoodAlert: int.tryParse(minGood.text.trim()) ?? 0,
            maxDefectAlert: int.tryParse(maxDefect.text.trim()) ?? 0,
            isActive: isActive,
            totalIn: existing.totalIn,
            totalOut: existing.totalOut,
            defectBalance: existing.defectBalance,
            createdAt: existing.createdAt,
          ),
        );
      }
      await _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
      }
    }
  }

  Future<void> _delete(InventoryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الصنف؟'),
        content: Text(
          'سيتم حذف «${item.name}» وكل حركاته في كل المخازن نهائياً.',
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
                child: Text(
                  'لا توجد أصناف. أضف صنفاً بالزر بالأسفل.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ..._items.map(
                (item) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(item.name.characters.first),
                    ),
                    title: Text(
                      [
                        if (item.code.isNotEmpty) item.code,
                        item.name,
                      ].join(' • '),
                    ),
                    subtitle: Text(
                      [
                        'الوحدة: ${item.unit}',
                        if (item.category.isNotEmpty) item.category,
                        if (item.piecesPerCarton > 0)
                          'كرتون = ${item.piecesPerCarton} قطعة',
                        if (item.piecesPerBag > 0)
                          'كيس = ${item.piecesPerBag} قطعة',
                        if (item.unitLabel.isNotEmpty)
                          'الوحدة: ${item.unitLabel}',
                        if (item.minGoodAlert > 0)
                          'حد التنبيه: ${item.minGoodAlert}',
                        'المتبقي الجيد: ${formatQty(item.balance)}',
                        if (item.defectBalance != 0)
                          'التالف: ${formatQty(item.defectBalance)}',
                        if (!item.isActive) 'معطل',
                      ].join(' • '),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (SamSession.can('edit'))
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _showForm(item),
                          ),
                        if (SamSession.can('delete'))
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _delete(item),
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
              label: const Text('صنف جديد'),
            )
          : null,
    );
  }
}
