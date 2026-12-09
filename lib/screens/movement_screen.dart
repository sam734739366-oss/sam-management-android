import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../models/inventory_item.dart';

/// نموذج تسجيل دخول بضاعة أو خروج بضاعة إلى مخزن محدد.
/// الكمية بالقطع، مع كراتين وأكياس اختيارية تتحول إلى قطع حسب الصنف
/// (قطع/كرتون و قطع/كيس كما في سطح المكتب).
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
  final _db = InventoryDb.instance;

  List<InventoryItem> _items = [];
  List<Warehouse> _warehouses = [];
  int? _selectedId;
  int? _warehouseId;
  String _bucket = 'good';
  double _warehouseBalance = 0;
  bool _loading = true;
  bool _saving = false;

  final _newNameController = TextEditingController();
  final _newCodeController = TextEditingController();
  final _newUnitController = TextEditingController(text: 'قطعة');
  final _newCategoryController = TextEditingController();
  final _newPiecesPerCartonController = TextEditingController();
  final _newPiecesPerBagController = TextEditingController();
  final _piecesController = TextEditingController();
  final _cartonsController = TextEditingController();
  final _bagsController = TextEditingController();
  final _noteController = TextEditingController();
  DateTime _date = DateTime.now();

  bool get _isNewItem => _selectedId == null && _items.isEmpty;
  bool get _useNewItem => _selectedId == -1 || _isNewItem;

  InventoryItem? get _selectedItem {
    for (final item in _items) {
      if (item.id == _selectedId) return item;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    for (final c in [
      _newNameController,
      _newCodeController,
      _newUnitController,
      _newCategoryController,
      _newPiecesPerCartonController,
      _newPiecesPerBagController,
      _piecesController,
      _cartonsController,
      _bagsController,
      _noteController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _reload() async {
    final warehouses = await _db.getWarehouses();
    final result = await _db.getItemsWithBalance();
    if (!mounted) return;
    setState(() {
      _warehouses = warehouses;
      _items = result;
      if (_items.isNotEmpty && _selectedId == null) {
        _selectedId = _items.first.id;
      }
      if (_warehouses.isNotEmpty && _warehouseId == null) {
        _warehouseId = _warehouses.first.id;
      }
      _loading = false;
    });
    await _refreshBalance();
  }

  Future<void> _refreshBalance() async {
    if (_useNewItem || _selectedId == null || _warehouseId == null) {
      if (mounted) setState(() => _warehouseBalance = 0);
      return;
    }
    final balance = await _db.getBalance(
      itemId: _selectedId!,
      warehouseId: _warehouseId!,
      bucket: _bucket,
    );
    if (!mounted) return;
    setState(() => _warehouseBalance = balance);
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

  double _parseQty(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll('٫', '.')) ?? 0;

  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.trim()) ?? 0;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_warehouseId == null) {
      _showError('اختر مخزناً أولاً');
      return;
    }

    int piecesPerCarton = _selectedItem?.piecesPerCarton ?? 0;
    int piecesPerBag = _selectedItem?.piecesPerBag ?? 0;
    if (_useNewItem) {
      piecesPerCarton = _parseInt(_newPiecesPerCartonController);
      piecesPerBag = _parseInt(_newPiecesPerBagController);
    }
    final loose = _parseQty(_piecesController);
    final cartons = _parseQty(_cartonsController);
    final bags = _parseQty(_bagsController);
    final totalPieces =
        loose + cartons * piecesPerCarton + bags * piecesPerBag;
    if (totalPieces <= 0) {
      _showError(
          'اكتب الكمية بالقطع، أو بالكراتين/الأكياس بعد ضبط قطع كل كرتون وكيس');
      return;
    }

    setState(() => _saving = true);
    try {
      int itemId;
      if (_useNewItem) {
        if (!widget.isIn) {
          _showError('اختر صنفاً موجوداً للخروج، أو سجّل دخوله أولاً');
          return;
        }
        itemId = await _db.addItem(
          name: _newNameController.text,
          unit: _newUnitController.text,
          code: _newCodeController.text,
          category: _newCategoryController.text,
          piecesPerCarton: piecesPerCarton,
          piecesPerBag: piecesPerBag,
        );
      } else {
        itemId = _selectedId!;
      }

      await _db.addMovement(
        itemId: itemId,
        warehouseId: _warehouseId!,
        type: widget.isIn ? 'in' : 'out',
        quantity: totalPieces,
        bucket: _bucket,
        cartonQty: cartons,
        bagQty: bags,
        note: _noteController.text,
        date: _date,
      );

      widget.onSaved();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isIn
                ? 'تم تسجيل دخول ${formatQty(totalPieces)} قطعة بنجاح'
                : 'تم تسجيل خروج ${formatQty(totalPieces)} قطعة بنجاح',
          ),
        ),
      );
      _piecesController.clear();
      _cartonsController.clear();
      _bagsController.clear();
      _noteController.clear();
      await _reload();
      if (_useNewItem && mounted) {
        setState(() => _selectedId = itemId);
        await _refreshBalance();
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

  InputDecoration _field(String label) => InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    final selected = _selectedItem;
    final showCartonBag = _useNewItem ||
        (selected != null &&
            (selected.piecesPerCarton > 0 || selected.piecesPerBag > 0));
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
                ? 'أضف كمية وصلت إلى مخزن محدد.'
                : 'أضف كمية خرجت من مخزن محدد، ولن تتجاوز متبقيه من نفس النوع.',
          ),
          const SizedBox(height: 20),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            DropdownButtonFormField<int>(
              initialValue: _warehouseId,
              decoration: _field('المخزن'),
              items: _warehouses
                  .map((w) => DropdownMenuItem<int>(
                        value: w.id,
                        child: Text('${w.name} (${w.code})'),
                      ))
                  .toList(),
              onChanged: (value) {
                setState(() => _warehouseId = value);
                _refreshBalance();
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _useNewItem ? -1 : _selectedId,
              decoration: _field('الصنف'),
              hint: const Text('اختر صنفاً'),
              items: [
                ..._items.map(
                  (item) => DropdownMenuItem<int>(
                    value: item.id,
                    child: Text(
                      '${item.code.isEmpty ? '' : '${item.code} - '}${item.name} (${formatQty(item.balance)} ${item.unit})',
                    ),
                  ),
                ),
                const DropdownMenuItem<int>(
                  value: -1,
                  child: Text('+ صنف جديد'),
                ),
              ],
              onChanged: (value) {
                setState(() => _selectedId = value);
                _refreshBalance();
              },
            ),
            if (_useNewItem) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _newCodeController,
                decoration: _field('كود الصنف (اختياري، يُولّد تلقائياً)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _newNameController,
                decoration: _field('اسم الصنف الجديد'),
                validator: (value) =>
                    value == null || value.trim().isEmpty
                        ? 'اكتب اسم الصنف'
                        : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _newUnitController,
                decoration: _field('الوحدة الأساسية (قطعة، كيس، كرتون…)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _newCategoryController,
                decoration: _field('التصنيف (اختياري)'),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _newPiecesPerCartonController,
                    keyboardType: TextInputType.number,
                    decoration: _field('قطع/كرتون'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _newPiecesPerBagController,
                    keyboardType: TextInputType.number,
                    decoration: _field('قطع/كيس'),
                  ),
                ),
              ]),
            ],
            if (selected != null && !_useNewItem) ...[
              const SizedBox(height: 8),
              Text(
                'المتبقي هنا (${_bucket == 'defect' ? 'تالف' : 'جيد'}): ${formatQty(_warehouseBalance)} ${selected.unit}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'good', label: Text('بضاعة جيدة')),
                ButtonSegment(value: 'defect', label: Text('بضاعة تالفة')),
              ],
              selected: {_bucket},
              onSelectionChanged: (values) {
                setState(() => _bucket = values.first);
                _refreshBalance();
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _piecesController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: _field('الكمية بالقطع'),
            ),
            if (showCartonBag) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _cartonsController,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    decoration: _field('عدد الكراتين'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _bagsController,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    decoration: _field('عدد الأكياس'),
                  ),
                ),
              ]),
            ],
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
              decoration: _field('ملاحظة (اختياري)'),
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
                  : Icon(widget.isIn ? Icons.login : Icons.logout),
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
