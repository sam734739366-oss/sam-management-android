import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../models/inventory_item.dart';

/// نموذج تسجيل دخول بضاعة أو خروج بضاعة.
/// [isIn] = true للدخول ، false للخروج.
/// [onSaved] يُستدعى بعد الحفظ حتى تُحدِّث الشاشة الرئيسية أرقام الرصيد.
class MovementScreen extends StatefulWidget {
  const MovementScreen({
    super.key,
    required this.isIn,
    required this.onSaved,
  });

  final bool isIn;
  final VoidCallback onSaved;

  @override
  State<MovementScreen> createState() => _MovementScreenState();
}

class _MovementScreenState extends State<MovementScreen> {
  final _formKey = GlobalKey<FormState>();
  final _item = InventoryDb.instance;

  List<InventoryItem> _items = [];
  int? _selectedId;
  bool _loading = true;
  bool _saving = false;

  final _newNameController = TextEditingController();
  final _newUnitController = TextEditingController(text: 'قطعة');
  final _qtyController = TextEditingController();
  final _noteController = TextEditingController();
  DateTime _date = DateTime.now();

  bool get _isNewItem => _selectedId == null && _items.isEmpty;
  bool get _useNewItem => _selectedId == -1 || _isNewItem;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _newNameController.dispose();
    _newUnitController.dispose();
    _qtyController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final result = await _item.getItemsWithBalance();
    if (!mounted) return;
    setState(() {
      _items = result;
      if (_items.isNotEmpty && _selectedId == null) {
        _selectedId = _items.first.id;
      }
      _loading = false;
    });
  }

  InventoryItem? get _selectedItem {
    for (final item in _items) {
      if (item.id == _selectedId) return item;
    }
    return null;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final qty = double.tryParse(_qtyController.text.trim().replaceAll('٫', '.'));
    if (qty == null || qty <= 0) {
      _showError('اكتب كمية صحيحة أكبر من صفر');
      return;
    }

    setState(() => _saving = true);
    try {
      int itemId;
      if (_useNewItem) {
        // الخروج لصنف جديد غير منطقي، لأن رصيده صفر.
        if (!widget.isIn) {
          _showError('اختر صنفاً موجوداً للخروج، أو سجّل دخوله أولاً');
          return;
        }
        itemId = await _item.addItem(
          _newNameController.text,
          _newUnitController.text,
        );
      } else {
        itemId = _selectedId!;
      }

      await _item.addMovement(
        itemId: itemId,
        type: widget.isIn ? 'in' : 'out',
        quantity: qty,
        note: _noteController.text,
        date: _date,
      );

      widget.onSaved();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isIn
                ? 'تم تسجيل دخول ${formatQty(qty)} بنجاح'
                : 'تم تسجيل خروج ${formatQty(qty)} بنجاح',
          ),
        ),
      );
      _qtyController.clear();
      _noteController.clear();
      await _reload();
      // بعد إضافة صنف جديد اختره تلقائياً للحفظ التالي.
      if (_useNewItem) {
        final items = await _item.getItemsWithBalance();
        if (!mounted) return;
        setState(() {
          _items = items;
          _selectedId = itemId;
        });
      }
    } on FormatException catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError('حدث خطأ أثناء الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedItem;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.isIn ? 'تسجيل دخول بضاعة' : 'تسجيل خروج بضاعة',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            widget.isIn
                ? 'أضف كمية وصلت إلى المخزون اليوم.'
                : 'أضف كمية خرجت من المخزون، ولن تتجاوز الرصيد المتبقي.',
          ),
          const SizedBox(height: 20),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            DropdownButtonFormField<int>(
              initialValue: _useNewItem ? -1 : _selectedId,
              decoration: const InputDecoration(
                labelText: 'الصنف',
                border: OutlineInputBorder(),
              ),
              hint: const Text('اختر صنفاً'),
              items: [
                ..._items.map(
                  (item) => DropdownMenuItem<int>(
                    value: item.id,
                    child: Text(
                      '${item.name} (${formatQty(item.balance)} ${item.unit})',
                    ),
                  ),
                ),
                const DropdownMenuItem<int>(
                  value: -1,
                  child: Text('+ صنف جديد'),
                ),
              ],
              onChanged: (value) => setState(() => _selectedId = value),
            ),
            if (_useNewItem) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _newNameController,
                decoration: const InputDecoration(
                  labelText: 'اسم الصنف الجديد',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    value == null || value.trim().isEmpty
                        ? 'اكتب اسم الصنف'
                        : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _newUnitController,
                decoration: const InputDecoration(
                  labelText: 'الوحدة (قطعة، كيس، كرتون، لتر…)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            if (selected != null && !_useNewItem) ...[
              const SizedBox(height: 8),
              Text(
                'المتبقي حالياً: ${formatQty(selected.balance)} ${selected.unit}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _qtyController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'الكمية',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final qty = double.tryParse((value ?? '').trim());
                return qty == null || qty <= 0
                    ? 'اكتب كمية أكبر من صفر'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_outlined),
              title: Text(
                'التاريخ: ${_date.toIso8601String().substring(0, 10)}',
              ),
              trailing: const Text('تغيير'),
              onTap: _pickDate,
            ),
            TextFormField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      widget.isIn ? Icons.login : Icons.logout,
                    ),
              label: Text(widget.isIn ? 'حفظ الدخول' : 'حفظ الخروج'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
