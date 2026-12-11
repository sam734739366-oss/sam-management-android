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

  Future<void> _showForm([Map<String, Object?>? existing]) async {
    final now = DateTime.now();
    final name = TextEditingController(
        text: '${existing?['name'] ?? now.year}');
    final start = TextEditingController(
        text: '${existing?['start_date'] ?? '${now.year}-01-01'}');
    final end = TextEditingController(
        text: '${existing?['end_date'] ?? '${now.year}-12-31'}');
    var activate = ((existing?['is_active'] as num?)?.toInt() ?? 0) == 1;
    final formKey = GlobalKey<FormState>();
    Future<void> pick(TextEditingController controller) async {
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
                    onTap: () => pick(start),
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
                    onTap: () => pick(end),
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
                    onChanged: (v) =>
                        setDialogState(() => activate = v),
                  ),
                ],
              ),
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _activate(Map<String, Object?> year) async {
    await InventoryDb.instance.activateFiscalYear((year['id'] as num).toInt());
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('السنوات المالية')),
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
                      'بيانات الترحيل من سطح المكتب محفوظة في fiscal_rollovers وتظهر كما هي.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_years.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('لا توجد سنوات مالية.',
                        textAlign: TextAlign.center),
                  ),
                for (final year in _years)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Icon(((year['is_active'] as num?)?.toInt() ??
                                    0) ==
                                1
                            ? Icons.check_circle
                            : Icons.calendar_month_outlined),
                      ),
                      title: Text('${year['name']}'),
                      subtitle: Text(
                          '${year['start_date']} — ${year['end_date']}'
                          '${((year['is_active'] as num?)?.toInt() ?? 0) == 1 ? ' • نشطة' : ''}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _showForm(year);
                          } else if (value == 'activate') {
                            _activate(year);
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                              value: 'edit', child: Text('تعديل')),
                          if (((year['is_active'] as num?)?.toInt() ?? 0) !=
                              1)
                            const PopupMenuItem(
                                value: 'activate', child: Text('تفعيل')),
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
