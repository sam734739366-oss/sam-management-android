import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../db/smart_reports_db.dart';
import '../models/inventory_item.dart';
import '../models/report_result.dart';
import '../services/print_service.dart';

/// مركز التقارير الذكية — إدارة القوالب والأسعار والأهداف + تقارير الإنتاج والخطط والمبيعات.
class SmartReportsScreen extends StatefulWidget {
  const SmartReportsScreen({super.key});

  @override
  State<SmartReportsScreen> createState() => _SmartReportsScreenState();
}

class _SmartReportsScreenState extends State<SmartReportsScreen> {
  String _page = 'production';
  String _from = '';
  String _to = '';
  int? _profileId;
  int? _warehouseId;
  bool _closed = true;
  int _horizon = 30;
  bool _busy = false;

  List<Map<String, Object?>> _profiles = [];
  List<Warehouse> _warehouses = [];
  List<InventoryItem> _items = [];
  ReportResult? _result;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final profiles = await SmartReportsDb.instance.listSmartProfiles();
    final whs = await InventoryDb.instance.getWarehouses();
    final items = await InventoryDb.instance.getItemsWithBalance();
    if (!mounted) return;
    setState(() {
      _profiles = profiles;
      _warehouses = whs;
      _items = items;
      if (_profileId == null && profiles.isNotEmpty) {
        _profileId = (profiles.first['id'] as num).toInt();
      }
    });
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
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
      ReportResult res;
      if (_page == 'production') {
        if (_profileId == null) {
          throw const FormatException('أنشئ قالب تقرير ذكي أولاً.');
        }
        res = await SmartReportsDb.instance.runSmartProductionReport(
          profileId: _profileId!,
          dateFrom: _from,
          dateTo: _to,
          warehouseId: _warehouseId,
          closed: _closed,
        );
      } else {
        res = await SmartReportsDb.instance.runSmartSalesReport(
          page: _page,
          dateFrom: _from,
          dateTo: _to,
          horizonDays: _horizon,
        );
      }
      if (!mounted) return;
      setState(() => _result = res);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showProfileDialog([Map<String, Object?>? existing]) async {
    final name = TextEditingController(text: '${existing?['name'] ?? ''}');
    final sizeLabel = TextEditingController(
      text: '${existing?['size_label'] ?? ''}',
    );
    final tolerance = TextEditingController(
      text: '${existing?['tolerance'] ?? 0}',
    );
    final mappings = <Map<String, Object?>>[
      for (final m in (existing?['items'] as List? ?? const []))
        if (m is Map) Map<String, Object?>.from(m),
    ];

    int? pickItemId = _items.isEmpty ? null : _items.first.id;
    String pickRole = 'raw_new';
    String pickSource = 'prod_issue';

    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'قالب تقرير ذكي' : 'تعديل القالب'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: name,
                      decoration: const InputDecoration(
                        labelText: 'اسم القالب *',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'الاسم مطلوب' : null,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: sizeLabel,
                            decoration: const InputDecoration(
                              labelText: 'الحجم / الفئة',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: tolerance,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'سماحية الفرق',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    const Text(
                      'ربط الأصناف بالأدوار',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      initialValue: pickItemId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الصنف',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final it in _items)
                          DropdownMenuItem(
                            value: it.id,
                            child: Text('${it.code} — ${it.name}'),
                          ),
                      ],
                      onChanged: (v) => setDialogState(() => pickItemId = v),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: pickRole,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الدور',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final e in smartProfileRoleLabels.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        final allowed = smartRoleAllowedSources[v]!;
                        setDialogState(() {
                          pickRole = v;
                          if (!allowed.contains(pickSource)) {
                            pickSource = allowed.first;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: pickSource,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'نوع المستند',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final s in smartRoleAllowedSources[pickRole]!)
                          DropdownMenuItem(
                            value: s,
                            child: Text(smartSourceKindLabels[s] ?? s),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => pickSource = v);
                      },
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: pickItemId == null
                          ? null
                          : () {
                              final item = _items.firstWhere(
                                (e) => e.id == pickItemId,
                              );
                              setDialogState(() {
                                mappings.add({
                                  'item_id': item.id,
                                  'itemName': item.name,
                                  'role': pickRole,
                                  'source_kind': pickSource,
                                });
                              });
                            },
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة الربط'),
                    ),
                    for (var i = 0; i < mappings.length; i++)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${mappings[i]['itemName'] ?? mappings[i]['item_id']}',
                        ),
                        subtitle: Text(
                          '${smartProfileRoleLabels[mappings[i]['role']] ?? mappings[i]['role']} • ${smartSourceKindLabels[mappings[i]['source_kind']] ?? mappings[i]['source_kind']}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () =>
                              setDialogState(() => mappings.removeAt(i)),
                        ),
                      ),
                  ],
                ),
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
      final newId = await SmartReportsDb.instance.saveSmartProfile(
        id: (existing?['id'] as num?)?.toInt(),
        name: name.text,
        sizeLabel: sizeLabel.text,
        tolerance: int.tryParse(tolerance.text.trim()) ?? 0,
        items: mappings,
      );
      await _loadData();
      if (mounted) setState(() => _profileId = newId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _showPriceDialog() async {
    if (_profileId == null) return;
    final prices = await SmartReportsDb.instance.listSmartPrices(_profileId!);
    if (!mounted) return;
    final amount = TextEditingController();
    final validFrom = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    var role = 'raw_new_cost';

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('أسعار التقرير الذكي'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: role,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'بند السعر',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final e in smartPriceRoleLabels.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => role = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: amount,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'السعر',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: validFrom,
                          decoration: const InputDecoration(
                            labelText: 'ساري من (YYYY-MM-DD)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () async {
                      final val = double.tryParse(amount.text.trim());
                      if (val == null) return;
                      await SmartReportsDb.instance.saveSmartPrice(
                        profileId: _profileId!,
                        role: role,
                        amount: val,
                        validFrom: validFrom.text.trim(),
                      );
                      final updated = await SmartReportsDb.instance
                          .listSmartPrices(_profileId!);
                      prices
                        ..clear()
                        ..addAll(updated);
                      amount.clear();
                      setDialogState(() {});
                    },
                    child: const Text('إضافة السعر'),
                  ),
                  const Divider(height: 16),
                  for (final p in prices)
                    ListTile(
                      dense: true,
                      title: Text(
                        '${smartPriceRoleLabels[p['role']] ?? p['role']}: ${p['amount']}',
                      ),
                      subtitle: Text('من ${p['valid_from']}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () async {
                          await SmartReportsDb.instance.deleteSmartPrice(
                            (p['id'] as num).toInt(),
                          );
                          final updated = await SmartReportsDb.instance
                              .listSmartPrices(_profileId!);
                          prices
                            ..clear()
                            ..addAll(updated);
                          setDialogState(() {});
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final currentProfile = _profiles.cast<Map<String, Object?>?>().firstWhere(
      (p) => (p?['id'] as num?)?.toInt() == _profileId,
      orElse: () => null,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('التقارير الذكية'),
        actions: [
          if (result != null)
            IconButton(
              tooltip: 'طباعة / PDF',
              onPressed: () => PrintService.printReport(result),
              icon: const Icon(Icons.print_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _page,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'نوع التقرير الذكي',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(
                value: 'production',
                child: Text('مطابقة الإنتاج والتكاليف'),
              ),
              DropdownMenuItem(
                value: 'ready',
                child: Text('ملخص المبيعات والمرتجع'),
              ),
              DropdownMenuItem(
                value: 'customers',
                child: Text('تحليل العملاء'),
              ),
              DropdownMenuItem(
                value: 'ranking',
                child: Text('ترتيب الأصناف بالمبيعات'),
              ),
              DropdownMenuItem(
                value: 'plans',
                child: Text('الخطط المستقبلية والتوقع'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _page = v);
            },
          ),
          const SizedBox(height: 10),
          if (_page == 'production') ...[
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    initialValue: _profileId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'قالب الإنتاج',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final p in _profiles)
                        DropdownMenuItem(
                          value: (p['id'] as num).toInt(),
                          child: Text('${p['name']}'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _profileId = v),
                  ),
                ),
                IconButton(
                  tooltip: 'قالب جديد',
                  onPressed: () => _showProfileDialog(),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                if (currentProfile != null)
                  IconButton(
                    tooltip: 'تعديل القالب',
                    onPressed: () => _showProfileDialog(currentProfile),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                if (currentProfile != null)
                  IconButton(
                    tooltip: 'الأسعار',
                    onPressed: _showPriceDialog,
                    icon: const Icon(Icons.attach_money),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              initialValue: _warehouseId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'المخزن (اختياري)',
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
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('الفترة مغلقة'),
              subtitle: const Text(
                'إذا كانت مفتوحة يُعد الفرق خاماً تحت التشغيل',
              ),
              value: _closed,
              onChanged: (v) => setState(() => _closed = v),
            ),
          ],
          if (_page == 'plans') ...[
            DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: _horizon,
              decoration: const InputDecoration(
                labelText: 'أفق التخطيط',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: const [
                DropdownMenuItem(value: 30, child: Text('30 يوماً')),
                DropdownMenuItem(value: 90, child: Text('90 يوماً')),
                DropdownMenuItem(value: 365, child: Text('365 يوماً')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _horizon = v);
              },
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              if (_page != 'plans') ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(isFrom: true),
                    icon: const Icon(Icons.event),
                    label: Text(_from.isEmpty ? 'من تاريخ' : _from),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: false),
                  icon: const Icon(Icons.event),
                  label: Text(_to.isEmpty ? 'إلى تاريخ' : _to),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy ? null : _run,
            icon: const Icon(Icons.insights),
            label: Text(_busy ? 'جار التحليل…' : 'تشغيل التقرير الذكي'),
          ),
          if (result != null) ...[
            const SizedBox(height: 14),
            if (result.totals.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final e in result.totals.entries)
                    Chip(label: Text('${e.key}: ${e.value}')),
                ],
              ),
            const SizedBox(height: 8),
            if (result.rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'لا توجد بيانات مطابقة.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: [
                    for (final c in result.columns) DataColumn(label: Text(c)),
                  ],
                  rows: [
                    for (final r in result.rows)
                      DataRow(
                        cells: [for (final cell in r) DataCell(Text(cell))],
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
