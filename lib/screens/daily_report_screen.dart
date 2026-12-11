import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../db/smart_reports_db.dart';
import '../models/inventory_item.dart';
import '../services/print_service.dart';

/// شاشة التقرير اليومي — صنف × مخزن: وارد الفترة، صادر الفترة، والمتبقي.
class DailyReportScreen extends StatefulWidget {
  const DailyReportScreen({super.key});

  @override
  State<DailyReportScreen> createState() => _DailyReportScreenState();
}

class _DailyReportScreenState extends State<DailyReportScreen> {
  String _from = DateTime.now().toIso8601String().substring(0, 10);
  String _to = DateTime.now().toIso8601String().substring(0, 10);
  bool _good = true;
  bool _defect = false;
  bool _includeCustomer = false;
  bool _includeOpening = false;
  bool _showPacks = true;
  bool _showAll = false;
  int? _warehouseId;
  bool _busy = false;

  List<Warehouse> _warehouses = [];
  DailyReportData? _data;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final whs = await InventoryDb.instance.getWarehouses();
    if (!mounted) return;
    setState(() => _warehouses = whs);
    await _run();
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = DateTime.tryParse(isFrom ? _from : _to) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      final text = picked.toIso8601String().substring(0, 10);
      if (isFrom) {
        _from = text;
      } else {
        _to = text;
      }
    });
  }

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      final buckets = <String>[if (_good) 'good', if (_defect) 'defect'];
      if (buckets.isEmpty) buckets.add('good');
      final res = await SmartReportsDb.instance.dailyReport(
        dateFrom: _from,
        dateTo: _to,
        buckets: buckets,
        includeCustomer: _includeCustomer,
        includeOpening: _includeOpening,
        warehouseIds: _warehouseId == null ? const [] : [_warehouseId!],
      );
      if (!mounted) return;
      setState(() => _data = res);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر تشغيل التقرير: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _packSummary(DailyReportRow row) {
    final parts = <String>[];
    if (row.perCarton > 0) {
      final c = row.totalBalance ~/ row.perCarton;
      final r = row.totalBalance % row.perCarton;
      parts.add(r == 0 ? '$c كرتون' : '$c كرتون + $r');
    }
    if (row.perBag > 0) {
      final b = row.totalBalance ~/ row.perBag;
      final r = row.totalBalance % row.perBag;
      parts.add(r == 0 ? '$b كيس' : '$b كيس + $r');
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final visibleRows = data == null
        ? const <DailyReportRow>[]
        : data.rows.where((row) {
            if (_showAll) return true;
            return row.totalIn != 0 ||
                row.totalOut != 0 ||
                row.totalBalance != 0 ||
                (_includeOpening && row.totalOpening != 0);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('التقرير اليومي'),
        actions: [
          if (data != null)
            IconButton(
              tooltip: 'طباعة / PDF',
              onPressed: () => PrintService.printReport(
                data.toPrintableReport(showPacks: _showPacks),
              ),
              icon: const Icon(Icons.print_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: true),
                  icon: const Icon(Icons.event),
                  label: Text('من: $_from'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: false),
                  icon: const Icon(Icons.event),
                  label: Text('إلى: $_to'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            initialValue: _warehouseId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'المخزن',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: [
              const DropdownMenuItem(value: null, child: Text('كل المخازن')),
              for (final w in _warehouses)
                DropdownMenuItem(value: w.id, child: Text(w.name)),
            ],
            onChanged: (v) => setState(() => _warehouseId = v),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              FilterChip(
                label: const Text('سليم'),
                selected: _good,
                onSelected: (v) => setState(() => _good = v),
              ),
              FilterChip(
                label: const Text('تالف'),
                selected: _defect,
                onSelected: (v) => setState(() => _defect = v),
              ),
              FilterChip(
                label: const Text('خام عميل'),
                selected: _includeCustomer,
                onSelected: (v) => setState(() => _includeCustomer = v),
              ),
              FilterChip(
                label: const Text('إظهار الافتتاحي'),
                selected: _includeOpening,
                onSelected: (v) => setState(() => _includeOpening = v),
              ),
              FilterChip(
                label: const Text('الكراتين/الأكياس'),
                selected: _showPacks,
                onSelected: (v) => setState(() => _showPacks = v),
              ),
              FilterChip(
                label: const Text('عرض الساكنة'),
                selected: _showAll,
                onSelected: (v) => setState(() => _showAll = v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy ? null : _run,
            icon: const Icon(Icons.play_arrow),
            label: Text(_busy ? 'جار التشغيل…' : 'عرض التقرير اليومي'),
          ),
          if (data != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_includeOpening)
                  Chip(label: Text('الافتتاحي: ${data.grandOpening}')),
                Chip(label: Text('وارد الفترة: ${data.grandIn}')),
                Chip(label: Text('صادر الفترة: ${data.grandOut}')),
                Chip(label: Text('المتبقي: ${data.grandBalance}')),
              ],
            ),
            if (data.totalsByUnit.length > 1) ...[
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'الإجمالي حسب الوحدة',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      for (final u in data.totalsByUnit)
                        Text(
                          '${u.unit} (${u.itemsCount} صنف): وارد ${u.inQty} • صادر ${u.outQty} • متبقي ${u.balance}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (visibleRows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'لا توجد حركات أو أرصدة في الفترة المحددة.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 16,
                  headingRowHeight: 40,
                  dataRowMinHeight: 38,
                  dataRowMaxHeight: 58,
                  columns: [
                    const DataColumn(label: Text('الصنف')),
                    const DataColumn(label: Text('الوحدة')),
                    if (_includeOpening)
                      const DataColumn(label: Text('افتتاحي'), numeric: true),
                    for (final w in data.warehouses) ...[
                      DataColumn(label: Text('${w.name}\nوارد'), numeric: true),
                      DataColumn(label: Text('${w.name}\nصادر'), numeric: true),
                      DataColumn(
                        label: Text('${w.name}\nمتبقي'),
                        numeric: true,
                      ),
                    ],
                    const DataColumn(label: Text('إجمالي وارد'), numeric: true),
                    const DataColumn(label: Text('إجمالي صادر'), numeric: true),
                    const DataColumn(label: Text('المتبقي'), numeric: true),
                    if (_showPacks) const DataColumn(label: Text('التعبئة')),
                  ],
                  rows: [
                    for (final row in visibleRows)
                      DataRow(
                        cells: [
                          DataCell(Text('${row.itemCode} — ${row.itemName}')),
                          DataCell(Text(row.baseUnit)),
                          if (_includeOpening)
                            DataCell(Text('${row.totalOpening}')),
                          for (final w in data.warehouses) ...[
                            DataCell(Text('${row.cells[w.id]?.inQty ?? 0}')),
                            DataCell(Text('${row.cells[w.id]?.outQty ?? 0}')),
                            DataCell(Text('${row.cells[w.id]?.balance ?? 0}')),
                          ],
                          DataCell(Text('${row.totalIn}')),
                          DataCell(Text('${row.totalOut}')),
                          DataCell(
                            Text(
                              '${row.totalBalance}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (_showPacks) DataCell(Text(_packSummary(row))),
                        ],
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
