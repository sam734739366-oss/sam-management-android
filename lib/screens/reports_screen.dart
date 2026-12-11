import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../models/inventory_item.dart';
import '../models/report_result.dart';
import '../models/sam_doc.dart';
import '../services/print_service.dart';
import 'daily_report_screen.dart';
import 'smart_reports_screen.dart';

/// التقارير السبعة عشر الموجودة في سطح المكتب v0.15.0.
const Map<String, String> samReports = {
  'stock_status': 'أرصدة الأصناف',
  'total_stock': 'متبقي المخزون الكلي',
  'movements': 'حركة المخزون',
  'item_ledger': 'كشف حساب صنف',
  'warehouse_flow': 'حركة المخازن',
  'shortage': 'الأصناف الناقصة',
  'damage': 'التالف والهدر',
  'party_balance': 'حساب الأطراف',
  'documents_report': 'تقرير المستندات',
  'today_sales': 'مبيعات اليوم',
  'production_receipts': 'استلام الإنتاج',
  'category': 'تقرير الفئات',
  'production_gap': 'عجز وتالف الإنتاج',
  'customer_raw': 'متابعة خام العميل',
  'customer_statement': 'كشف حساب العملاء',
  'supplier_statement': 'كشف حساب الموردين',
  'item_report': 'تقرير الصنف',
};

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _report = 'stock_status';
  String _from = '';
  String _to = '';
  int? _warehouseId;
  int? _itemId;
  int? _partyId;
  String _kind = '';
  bool _busy = false;
  ReportResult? _result;

  List<Warehouse> _warehouses = [];
  List<InventoryItem> _items = [];
  List<Party> _parties = [];

  @override
  void initState() {
    super.initState();
    _loadLists();
  }

  Future<void> _loadLists() async {
    final warehouses = await InventoryDb.instance.getAllWarehouses();
    final items = await InventoryDb.instance.getItemsWithBalance();
    final parties = await InventoryDb.instance.getParties();
    if (!mounted) return;
    setState(() {
      _warehouses = warehouses;
      _items = items;
      _parties = parties;
    });
  }

  Future<void> _pickDate({required bool from}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      final text = picked.toIso8601String().substring(0, 10);
      if (from) {
        _from = text;
      } else {
        _to = text;
      }
    });
  }

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      final result = await InventoryDb.instance.runReport(
        _report,
        ReportFilters(
          from: _from,
          to: _to,
          warehouseId: _warehouseId,
          itemId: _itemId,
          partyId: _partyId,
          kind: _kind,
        ),
      );
      if (!mounted) return;
      setState(() => _result = result);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر إنشاء التقرير: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _needsWarehouse =>
      _report == 'stock_status' ||
      _report == 'total_stock' ||
      _report == 'movements' ||
      _report == 'shortage' ||
      _report == 'damage' ||
      _report == 'item_report';

  bool get _needsItem =>
      _report == 'movements' ||
      _report == 'item_ledger' ||
      _report == 'item_report';

  bool get _needsParty =>
      _report == 'party_balance' ||
      _report == 'customer_statement' ||
      _report == 'supplier_statement' ||
      _report == 'documents_report';

  bool get _needsKind =>
      _report == 'party_balance' || _report == 'documents_report';

  bool get _needsDates => _report != 'shortage' && _report != 'customer_raw';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('التقارير'),
        actions: [
          IconButton(
            tooltip: 'التقرير اليومي',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DailyReportScreen()),
            ),
            icon: const Icon(Icons.today_outlined),
          ),
          IconButton(
            tooltip: 'التقارير الذكية',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SmartReportsScreen()),
            ),
            icon: const Icon(Icons.insights_outlined),
          ),
          if (_result != null)
            IconButton(
              tooltip: 'طباعة / PDF',
              onPressed: () => PrintService.printReport(_result!),
              icon: const Icon(Icons.print_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _report,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'التقرير',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final entry in samReports.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _report = v;
                _result = null;
              });
            },
          ),
          const SizedBox(height: 10),
          if (_needsDates)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(from: true),
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(_from.isEmpty ? 'من تاريخ' : _from),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(from: false),
                    icon: const Icon(Icons.event_available, size: 18),
                    label: Text(_to.isEmpty ? 'إلى تاريخ' : _to),
                  ),
                ),
                if (_from.isNotEmpty || _to.isNotEmpty)
                  IconButton(
                    onPressed: () => setState(() {
                      _from = '';
                      _to = '';
                    }),
                    icon: const Icon(Icons.clear),
                  ),
              ],
            ),
          if (_needsWarehouse) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              initialValue: _warehouseId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'المخزن (اختياري)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('كل المخازن'),
                ),
                for (final wh in _warehouses)
                  DropdownMenuItem<int?>(value: wh.id, child: Text(wh.name)),
              ],
              onChanged: (v) => setState(() => _warehouseId = v),
            ),
          ],
          if (_needsItem) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              initialValue: _itemId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'الصنف (اختياري)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('كل الأصناف'),
                ),
                for (final item in _items)
                  DropdownMenuItem<int?>(
                    value: item.id,
                    child: Text(
                      '${item.code} — ${item.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _itemId = v),
            ),
          ],
          if (_needsParty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              initialValue: _partyId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'الطرف (اختياري)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('كل الأطراف'),
                ),
                for (final party in _parties)
                  DropdownMenuItem<int?>(
                    value: party.id,
                    child: Text(party.name),
                  ),
              ],
              onChanged: (v) => setState(() => _partyId = v),
            ),
          ],
          if (_needsKind) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _kind,
              decoration: const InputDecoration(
                labelText: 'نوع المستند (اختياري)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('الكل')),
                for (final kind in samDocKinds)
                  DropdownMenuItem(value: kind.key, child: Text(kind.ar)),
              ],
              onChanged: (v) => setState(() => _kind = v ?? ''),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : _run,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow),
            label: Text(_busy ? 'جار إنشاء التقرير…' : 'عرض التقرير'),
          ),
          const SizedBox(height: 16),
          if (_result != null) _ReportView(result: _result!),
        ],
      ),
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.result});

  final ReportResult result;

  @override
  Widget build(BuildContext context) {
    if (result.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'لا توجد بيانات مطابقة للفلاتر.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          result.title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        if (result.note.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(result.note, style: const TextStyle(fontSize: 12)),
        ],
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade400, width: .5),
            borderRadius: BorderRadius.circular(6),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStatePropertyAll(Colors.grey.shade200),
              columns: [
                for (final column in result.columns)
                  DataColumn(
                    label: Text(
                      column,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
              rows: [
                for (final row in result.rows)
                  DataRow(
                    cells: [for (final cell in row) DataCell(Text(cell))],
                  ),
              ],
            ),
          ),
        ),
        if (result.totals.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in result.totals.entries)
                Chip(
                  label: Text(
                    '${entry.key}: ${entry.value}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
