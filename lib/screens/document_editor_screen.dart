import 'package:flutter/material.dart';

import '../app/session.dart';
import '../db/inventory_db.dart';
import '../models/inventory_item.dart';
import '../models/sam_doc.dart';
import '../services/print_service.dart';

/// محرر مستند واحد بكل أنواع SAM v0.15.0.
class DocumentEditorScreen extends StatefulWidget {
  const DocumentEditorScreen({
    super.key,
    required this.kind,
    this.documentId,
    this.readOnly = false,
  });

  final String kind;
  final int? documentId;
  final bool readOnly;

  @override
  State<DocumentEditorScreen> createState() => _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends State<DocumentEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _date = TextEditingController();
  final _docNo = TextEditingController();
  final _externalNo = TextEditingController();
  final _invoiceValue = TextEditingController();
  final _blowingFee = TextEditingController();
  final _notes = TextEditingController();

  List<Warehouse> _warehouses = [];
  List<InventoryItem> _items = [];
  List<Party> _parties = [];
  List<Map<String, Object?>> _batches = [];

  int? _partyId;
  int? _warehouseId;
  int? _destWarehouseId;
  int? _batchId;
  final List<Map<String, Object?>> _lines = [];

  bool _loading = true;
  bool _saving = false;
  String _error = '';

  SamDocKind get _meta => samDocKindOf(widget.kind)!;
  bool get _editing => (widget.documentId ?? 0) > 0;
  bool get _canWrite =>
      !widget.readOnly && SamSession.can(_editing ? 'edit' : 'add');

  @override
  void initState() {
    super.initState();
    _date.text = DateTime.now().toIso8601String().substring(0, 10);
    _load();
  }

  @override
  void dispose() {
    _date.dispose();
    _docNo.dispose();
    _externalNo.dispose();
    _invoiceValue.dispose();
    _blowingFee.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = InventoryDb.instance;
    final warehouses = await db.getAllWarehouses();
    final items = await db.getItemsWithBalance();
    final parties = await db.getParties();
    final allParties = parties;
    final batches = await db.listTolling();
    Map<String, Object?>? doc;
    if (_editing) {
      doc = await db.getDocument(widget.documentId!);
    }
    if (!mounted) return;
    setState(() {
      _warehouses = warehouses.where((w) => w.isActive).toList();
      _items = items.where((i) => i.isActive).toList();
      _parties = allParties;
      _batches = batches;
      if (_warehouseId == null && _warehouses.isNotEmpty) {
        _warehouseId = _warehouses.first.id;
      }
      if (doc != null) {
        _date.text = '${doc['doc_date'] ?? _date.text}';
        _docNo.text = '${doc['doc_no'] ?? ''}';
        _externalNo.text = '${doc['external_no'] ?? ''}';
        _invoiceValue.text = '${doc['invoice_value'] ?? ''}';
        _blowingFee.text = '${doc['blowing_fee'] ?? ''}';
        _notes.text = '${doc['notes'] ?? ''}';
        _partyId = (doc['party_id'] as num?)?.toInt();
        _warehouseId = (doc['warehouse_id'] as num?)?.toInt() ?? _warehouseId;
        _destWarehouseId = (doc['dest_warehouse_id'] as num?)?.toInt();
        _batchId = (doc['batch_id'] as num?)?.toInt();
        _lines.clear();
        for (final raw in (doc['lines'] as List? ?? const [])) {
          if (raw is! Map) continue;
          _lines.add(Map<String, Object?>.from(raw));
        }
      }
      _loading = false;
    });
  }

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_date.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() => _date.text = picked.toIso8601String().substring(0, 10));
  }

  Future<void> _addLine([Map<String, Object?>? existing, int? index]) async {
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف أصنافاً أولاً من شاشة الأصناف.')),
      );
      return;
    }
    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => _LineDialog(
        items: _items,
        warehouses: _warehouses,
        meta: _meta,
        initial: existing,
        defaultWarehouseId: _warehouseId,
      ),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _lines.add(result);
      } else {
        _lines[index] = result;
      }
    });
  }

  void _removeLine(int index) {
    setState(() => _lines.removeAt(index));
  }

  Future<void> _save() async {
    if (!_canWrite) return;
    if (!_formKey.currentState!.validate()) return;
    if (_lines.isEmpty) {
      setState(() => _error = 'أضف سطراً واحداً على الأقل.');
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final payload = <String, Object?>{
        'id': widget.documentId,
        'kind': widget.kind,
        'doc_no': _docNo.text,
        'doc_date': _date.text,
        'external_no': _externalNo.text,
        'party_id': _partyId,
        'warehouse_id': _warehouseId,
        'dest_warehouse_id': _destWarehouseId,
        'batch_id': _batchId,
        'invoice_value': _invoiceValue.text,
        'blowing_fee': _blowingFee.text,
        'notes': _notes.text,
        'lines': _lines,
      };
      final saved = await InventoryDb.instance.saveDocument(payload);
      if (!mounted) return;
      final doc = await InventoryDb.instance.getDocument(saved.id);
      if (!mounted) return;
      if (saved.warnings.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('تم الحفظ مع تنبيه'),
            content: Text(saved.warnings.join('\n')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('حسناً'),
              ),
            ],
          ),
        );
      }
      if (!mounted) return;
      final printNow = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تم حفظ المستند'),
          content: Text(
            'رقم المستند: ${doc?['doc_no'] ?? ''}\n'
            'هل تريد طباعة المستند الآن؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('لاحقاً'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('طباعة'),
            ),
          ],
        ),
      );
      if (printNow == true && doc != null) {
        await PrintService.printDocument(doc);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _itemName(int id) {
    for (final item in _items) {
      if (item.id == id) return '${item.code} — ${item.name}';
    }
    return 'صنف #$id';
  }

  String _warehouseName(int? id) {
    for (final wh in _warehouses) {
      if (wh.id == id) return wh.name;
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(_meta.ar)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final isTransfer = widget.kind == 'transfer';
    final showParty =
        widget.kind == 'sale' ||
        widget.kind == 'purchase' ||
        widget.kind == 'tolling_in' ||
        widget.kind == 'prod_issue' ||
        widget.kind == 'prod_receipt' ||
        widget.kind == 'sale_return' ||
        widget.kind == 'purchase_return';
    final showValue =
        _meta.isTrade ||
        widget.kind == 'prod_receipt' ||
        widget.kind == 'tolling_in';
    final showBatch =
        widget.kind == 'prod_issue' ||
        widget.kind == 'prod_receipt' ||
        widget.kind == 'tolling_in';
    final partyFilter = widget.kind == 'sale' || widget.kind == 'sale_return'
        ? 'customer'
        : widget.kind == 'purchase' || widget.kind == 'purchase_return'
        ? 'supplier'
        : '';

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'تعديل ${_meta.ar}' : _meta.ar),
        actions: [
          if (_canWrite)
            IconButton(
              tooltip: 'حفظ',
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
          children: [
            if (_error.isNotEmpty)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    _error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _docNo,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'رقم النظام',
                      border: const OutlineInputBorder(),
                      hintText: 'يُولَّد تلقائياً',
                      suffixIcon: _editing
                          ? null
                          : IconButton(
                              tooltip: 'توليد رقم',
                              icon: const Icon(Icons.numbers),
                              onPressed: () async {
                                final no = await InventoryDb.instance.nextDocNo(
                                  widget.kind,
                                  _date.text,
                                );
                                setState(() => _docNo.text = no);
                              },
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _externalNo,
                    decoration: const InputDecoration(
                      labelText: 'الرقم الخارجي (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _date,
                    readOnly: true,
                    onTap: _pickDate,
                    decoration: const InputDecoration(
                      labelText: 'التاريخ',
                      border: OutlineInputBorder(),
                      suffixIcon: Icon(Icons.event),
                    ),
                  ),
                ),
                if (showParty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: _partyId,
                      decoration: const InputDecoration(
                        labelText: 'الطرف',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('بدون'),
                        ),
                        for (final party in _parties)
                          if (partyFilter.isEmpty ||
                              party.type == partyFilter ||
                              party.type == 'both')
                            DropdownMenuItem<int?>(
                              value: party.id,
                              child: Text(
                                '${party.name}${party.phone.isEmpty ? '' : ' — ${party.phone}'}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      ],
                      onChanged: (v) => setState(() => _partyId = v),
                    ),
                  ),
                ],
              ],
            ),
            if (showBatch) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                isExpanded: true,
                initialValue: _batchId,
                decoration: const InputDecoration(
                  labelText: 'دفعة خام العميل (اختياري)',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('بدون دفعة'),
                  ),
                  for (final batch in _batches)
                    DropdownMenuItem<int?>(
                      value: (batch['id'] as num).toInt(),
                      child: Text(
                        '${batch['doc_no']} — ${batch['partyName']} (${batch['remaining']} متبقٍ)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _batchId = v),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    isExpanded: true,
                    initialValue: _warehouseId,
                    decoration: InputDecoration(
                      labelText: isTransfer ? 'مخزن المصدر' : 'المخزن',
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      for (final wh in _warehouses)
                        DropdownMenuItem<int?>(
                          value: wh.id,
                          child: Text(wh.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _warehouseId = v),
                  ),
                ),
                if (isTransfer) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: _destWarehouseId,
                      decoration: const InputDecoration(
                        labelText: 'مخزن الوجهة',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final wh in _warehouses)
                          DropdownMenuItem<int?>(
                            value: wh.id,
                            child: Text(wh.name),
                          ),
                      ],
                      onChanged: (v) => setState(() => _destWarehouseId = v),
                    ),
                  ),
                ],
              ],
            ),
            if (showValue) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _invoiceValue,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'قيمة الفاتورة (اختياري)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _blowingFee,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'أجرة النفخ (اختياري)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'الأسطر (${_lines.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const Spacer(),
                if (_canWrite)
                  TextButton.icon(
                    onPressed: () => _addLine(),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة سطر'),
                  ),
              ],
            ),
            if (_lines.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'لا توجد أسطر بعد. اضغط «إضافة سطر».',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            for (var i = 0; i < _lines.length; i++)
              Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(
                    _itemName((_lines[i]['item_id'] as num?)?.toInt() ?? 0),
                  ),
                  subtitle: Text(
                    [
                      '${_lines[i]['pieces'] ?? 0} قطعة',
                      samBucketLabel('${_lines[i]['bucket'] ?? 'good'}'),
                      if (_meta.perLineWarehouse)
                        _warehouseName(
                          (_lines[i]['warehouse_id'] as num?)?.toInt(),
                        ),
                      if (widget.kind == 'adjustment')
                        ((_lines[i]['sign'] as num?)?.toInt() ?? 0) >= 0
                            ? 'زيادة'
                            : 'عجز',
                      if ('${_lines[i]['note'] ?? ''}'.trim().isNotEmpty)
                        '${_lines[i]['note']}',
                    ].join(' • '),
                  ),
                  trailing: _canWrite
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _addLine(_lines[i], i),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _removeLine(i),
                            ),
                          ],
                        )
                      : null,
                  onTap: _canWrite ? () => _addLine(_lines[i], i) : null,
                ),
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'ملاحظات',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            if (_canWrite)
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save),
                label: Text(_saving ? 'جار الحفظ…' : 'حفظ المستند'),
              )
            else
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'وضع العرض فقط — لا تملك صلاحية التعديل.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// نافذة سطر مستند: صنف، حالة، كمية، كراتين وأكياس، مخزن السطر، اتجاه التسوية.
class _LineDialog extends StatefulWidget {
  const _LineDialog({
    required this.items,
    required this.warehouses,
    required this.meta,
    this.initial,
    this.defaultWarehouseId,
  });

  final List<InventoryItem> items;
  final List<Warehouse> warehouses;
  final SamDocKind meta;
  final Map<String, Object?>? initial;
  final int? defaultWarehouseId;

  @override
  State<_LineDialog> createState() => _LineDialogState();
}

class _LineDialogState extends State<_LineDialog> {
  late int _itemId;
  late int _warehouseId;
  late String _bucket;
  late int _sign;
  late final TextEditingController _pieces;
  late final TextEditingController _cartons;
  late final TextEditingController _bags;
  late final TextEditingController _note;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _itemId =
        (initial?['item_id'] as num?)?.toInt() ??
        (widget.items.isNotEmpty ? widget.items.first.id : 0);
    _warehouseId =
        (initial?['warehouse_id'] as num?)?.toInt() ??
        widget.defaultWarehouseId ??
        (widget.warehouses.isNotEmpty ? widget.warehouses.first.id : 0);
    _bucket = '${initial?['bucket'] ?? 'good'}';
    _sign = (initial?['sign'] as num?)?.toInt() ?? 1;
    _pieces = TextEditingController(text: '${initial?['pieces'] ?? ''}'.trim());
    _cartons = TextEditingController(
      text: '${initial?['cartons'] ?? ''}'.trim(),
    );
    _bags = TextEditingController(text: '${initial?['bags'] ?? ''}'.trim());
    _note = TextEditingController(text: '${initial?['note'] ?? ''}'.trim());
  }

  @override
  void dispose() {
    _pieces.dispose();
    _cartons.dispose();
    _bags.dispose();
    _note.dispose();
    super.dispose();
  }

  void _autoPieces() {
    if (_pieces.text.trim().isNotEmpty) return;
    final item = widget.items.firstWhere(
      (i) => i.id == _itemId,
      orElse: () => widget.items.first,
    );
    final cartons = int.tryParse(_cartons.text.trim()) ?? 0;
    final bags = int.tryParse(_bags.text.trim()) ?? 0;
    final computed = cartons * item.piecesPerCarton + bags * item.piecesPerBag;
    if (computed > 0) {
      _pieces.text = '$computed';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('سطر المستند'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<int>(
              initialValue: _itemId == 0 ? null : _itemId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'الصنف',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final item in widget.items)
                  DropdownMenuItem(
                    value: item.id,
                    child: Text(
                      '${item.code} — ${item.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _itemId = v ?? _itemId),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _bucket,
                    decoration: const InputDecoration(
                      labelText: 'الحالة',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'good', child: Text('سليم')),
                      DropdownMenuItem(value: 'defect', child: Text('تالف')),
                    ],
                    onChanged: (v) => setState(() => _bucket = v ?? 'good'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _pieces,
                    keyboardType: TextInputType.number,
                    onTapOutside: (_) => _autoPieces(),
                    onEditingComplete: _autoPieces,
                    decoration: const InputDecoration(
                      labelText: 'القطع *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _cartons,
                    keyboardType: TextInputType.number,
                    onEditingComplete: _autoPieces,
                    decoration: const InputDecoration(
                      labelText: 'كراتين',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _bags,
                    keyboardType: TextInputType.number,
                    onEditingComplete: _autoPieces,
                    decoration: const InputDecoration(
                      labelText: 'أكياس',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (widget.meta.perLineWarehouse) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _warehouseId == 0 ? null : _warehouseId,
                decoration: const InputDecoration(
                  labelText: 'مخزن السطر',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final wh in widget.warehouses)
                    DropdownMenuItem(value: wh.id, child: Text(wh.name)),
                ],
                onChanged: (v) => setState(() => _warehouseId = v ?? 0),
              ),
            ],
            if (widget.meta.key == 'adjustment') ...[
              const SizedBox(height: 10),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('زيادة')),
                  ButtonSegment(value: -1, label: Text('عجز')),
                ],
                selected: {_sign},
                onSelectionChanged: (v) => setState(() => _sign = v.first),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'ملاحظة السطر',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            final pieces =
                int.tryParse(_pieces.text.trim().replaceAll(',', '')) ?? 0;
            if (_itemId <= 0) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('اختر الصنف')));
              return;
            }
            if (pieces <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('أدخل كمية أكبر من صفر')),
              );
              return;
            }
            if (widget.meta.perLineWarehouse && _warehouseId <= 0) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('اختر مخزن السطر')));
              return;
            }
            Navigator.pop(context, <String, Object?>{
              'item_id': _itemId,
              'warehouse_id': _warehouseId > 0 ? _warehouseId : null,
              'bucket': _bucket,
              'pieces': pieces,
              'cartons': int.tryParse(_cartons.text.trim()) ?? 0,
              'bags': int.tryParse(_bags.text.trim()) ?? 0,
              'cartons_part': 0,
              'bags_part': 0,
              'unit_count': 0,
              'unit_part': 0,
              'sign': widget.meta.key == 'adjustment' ? _sign : 1,
              'note': _note.text.trim(),
            });
          },
          child: const Text('إضافة'),
        ),
      ],
    );
  }
}
