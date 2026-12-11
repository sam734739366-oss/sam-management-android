import 'package:flutter/material.dart';

import '../db/inventory_db.dart';

/// السنوات المالية والترحيل — نفس جداول fiscal_years وfiscal_rollovers.
class FiscalScreen extends StatefulWidget {
  const FiscalScreen({super.key});

  @override
  State<FiscalScreen> createState() => _FiscalScreenState();
}

class _FiscalScreenState extends State<FiscalScreen> {
  List<Map<String, Object?>> _years = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final years = await InventoryDb.instance.getFiscalYears();
    if (!mounted) return;
    setState(() {
      _years = years;
      _loading = false;
    });
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(controller.text) ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      controller.text = picked.toIso8601String().substring(0, 10);
    }
  }

  Future<void> _showForm([Map<String, Object?>? existing]) async {
    final now = DateTime.now();
    final name = TextEditingController(
      text: '${existing?['name'] ?? now.year}',
    );
    final start = TextEditingController(
      text: '${existing?['start_date'] ?? '${now.year}-01-01'}',
    );
    final end = TextEditingController(
      text: '${existing?['end_date'] ?? '${now.year}-12-31'}',
    );
    var activate = ((existing?['is_active'] as num?)?.toInt() ?? 0) == 1;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'سنة مالية جديدة' : 'تعديل السنة'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'اسم السنة *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'اسم السنة مطلوب'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: start,
                    readOnly: true,
                    onTap: () => _pickDate(start),
                    decoration: const InputDecoration(
                      labelText: 'تاريخ البداية',
                      border: OutlineInputBorder(),
                      suffixIcon: Icon(Icons.event),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: end,
                    readOnly: true,
                    onTap: () => _pickDate(end),
                    decoration: const InputDecoration(
                      labelText: 'تاريخ النهاية',
                      border: OutlineInputBorder(),
                      suffixIcon: Icon(Icons.event),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('تفعيل هذه السنة'),
                    value: activate,
                    onChanged: (v) => setDialogState(() => activate = v),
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
      await InventoryDb.instance.saveFiscalYear(
        id: (existing?['id'] as num?)?.toInt(),
        name: name.text,
        startDate: start.text,
        endDate: end.text,
        activate: activate,
      );
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _showRolloverDialog() async {
    final nextYear = DateTime.now().year + 1;
    final name = TextEditingController(text: '$nextYear');
    final start = TextEditingController(text: '$nextYear-01-01');
    final end = TextEditingController(text: '$nextYear-12-31');
    final formKey = GlobalKey<FormState>();
    List<Map<String, Object?>>? preview;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('ترحيل وفتح سنة مالية جديدة'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'يُفتح عام جديد مع أخذ نسخة احتياطية قبل الترحيل وتسجيل لقطة الأرصدة الافتتاحية في fiscal_rollovers دون حذف السنوات السابقة أو تعديل حركات المخزون.',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: name,
                      decoration: const InputDecoration(
                        labelText: 'اسم السنة الجديدة *',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'اسم السنة مطلوب'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: start,
                      readOnly: true,
                      onTap: () => _pickDate(start),
                      decoration: const InputDecoration(
                        labelText: 'تاريخ بداية السنة الجديدة',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Icons.event),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: end,
                      readOnly: true,
                      onTap: () => _pickDate(end),
                      decoration: const InputDecoration(
                        labelText: 'تاريخ نهاية السنة الجديدة',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Icons.event),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final rows = await InventoryDb.instance
                            .fiscalOpeningSnapshot(start.text);
                        setDialogState(() => preview = rows);
                      },
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('معاينة الأرصدة الافتتاحية'),
                    ),
                    if (preview != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'عدد سطور الأرصدة الافتتاحية قبل ${start.text}: ${preview!.length}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      for (final row in preview!.take(8))
                        Text(
                          '• ${row['itemName']} (${row['warehouseName']}): ${row['pieces']} ${row['unit']}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      if (preview!.length > 8)
                        Text(
                          '… و ${preview!.length - 8} سطور أخرى',
                          style: const TextStyle(fontSize: 12),
                        ),
                    ],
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
              child: const Text('تنفيذ الترحيل'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      final result = await InventoryDb.instance.fiscalYearRollover(
        name: name.text,
        startDate: start.text,
        endDate: end.text,
      );
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم ترحيل وفتح ${result['name']} (${result['itemCount']} صنف، ${result['rowCount']} سطر افتتاحي).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _showRolloverDetails(Map<String, Object?> year) async {
    final info = await InventoryDb.instance.fiscalRolloverInfo(
      (year['id'] as num).toInt(),
    );
    if (!mounted) return;
    if (info == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا يوجد سجل ترحيل لهذه السنة.')),
      );
      return;
    }
    final opening = (info['opening'] as List).cast<Map<String, Object?>>();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('سجل ترحيل ${info['yearName']}'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('تاريخ الترحيل: ${info['createdAt']}'),
                Text('بداية الفترة: ${info['startDate']}'),
                Text(
                  'الأصناف: ${info['itemCount']} • العملاء: ${info['partyCount']} • الإجمالي: ${info['totalPieces']}',
                ),
                const Divider(height: 16),
                if (opening.isEmpty)
                  const Text('لا توجد أرصدة افتتاحية مسجلة.')
                else
                  for (final row in opening.take(40))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '${row['itemName']} — ${row['warehouseName']} (${row['bucket'] == 'defect' ? 'تالف' : 'سليم'}): ${row['pieces']}',
                        style: const TextStyle(fontSize: 12.5),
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
    );
  }

  Future<void> _activate(Map<String, Object?> year) async {
    await InventoryDb.instance.activateFiscalYear((year['id'] as num).toInt());
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('السنوات المالية والترحيل'),
        actions: [
          TextButton.icon(
            onPressed: _showRolloverDialog,
            icon: const Icon(Icons.fast_forward_outlined),
            label: const Text('ترحيل سنة'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
              children: [
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'السنة النشطة تحدّد بادئة أرقام المستندات: سنة ميلادية '
                      '(PREFIX-2026-0001) أو فترة مالية (PREFIX-20260101-0001). '
                      'زر «ترحيل سنة» يفتح سنة جديدة بأرصدة افتتاحية محفوظة في fiscal_rollovers مع نسخة احتياطية مسبقة.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_years.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'لا توجد سنوات مالية.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (final year in _years)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Icon(
                          ((year['is_active'] as num?)?.toInt() ?? 0) == 1
                              ? Icons.check_circle
                              : Icons.calendar_month_outlined,
                        ),
                      ),
                      title: Text('${year['name']}'),
                      subtitle: Text(
                        '${year['start_date']} — ${year['end_date']}'
                        '${((year['is_active'] as num?)?.toInt() ?? 0) == 1 ? ' • نشطة' : ''}'
                        '${year['rolled_at'] != null ? '\nمرحل في ${year['rolled_at']} (${year['rolloverItems']} صنف)' : ''}',
                      ),
                      isThreeLine: year['rolled_at'] != null,
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _showForm(year);
                          } else if (value == 'activate') {
                            _activate(year);
                          } else if (value == 'rollover') {
                            _showRolloverDetails(year);
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('تعديل'),
                          ),
                          if (((year['is_active'] as num?)?.toInt() ?? 0) != 1)
                            const PopupMenuItem(
                              value: 'activate',
                              child: Text('تفعيل'),
                            ),
                          if (year['rolled_at'] != null)
                            const PopupMenuItem(
                              value: 'rollover',
                              child: Text('تفاصيل الترحيل'),
                            ),
                        ],
                      ),
                      onTap: () => _showForm(year),
                    ),
                  ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showForm(),
        icon: const Icon(Icons.add),
        label: const Text('سنة مالية'),
      ),
    );
  }
}
