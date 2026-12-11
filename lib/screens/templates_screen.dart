import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../services/print_service.dart';

/// قوالب الطباعة الفارغة (نماذج يدوية) — نفس جدول print_templates.
class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key});

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  List<Map<String, Object?>> _templates = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final rows = await InventoryDb.instance.getPrintTemplates();
    if (!mounted) return;
    setState(() {
      _templates = rows;
      _loading = false;
    });
  }

  Future<void> _showForm([Map<String, Object?>? existing]) async {
    final name = TextEditingController(text: '${existing?['name'] ?? ''}');
    final title = TextEditingController(text: '${existing?['title'] ?? ''}');
    final subtitle =
        TextEditingController(text: '${existing?['subtitle'] ?? ''}');
    final rowCount =
        TextEditingController(text: '${existing?['row_count'] ?? 8}');
    final columns = TextEditingController(
      text: existing == null
          ? 'م, البيان, الوحدة, الكمية, ملاحظات'
          : _columnsOf(existing).join(', '),
    );
    var landscape = ((existing?['landscape'] as num?)?.toInt() ?? 0) == 1;
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title:
              Text(existing == null ? 'قالب طباعة جديد' : 'تعديل القالب'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'اسم القالب *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'اسم القالب مطلوب'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: title,
                    decoration: const InputDecoration(
                      labelText: 'عنوان النموذج *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'العنوان مطلوب'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: subtitle,
                    decoration: const InputDecoration(
                      labelText: 'العنوان الفرعي',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: columns,
                    decoration: const InputDecoration(
                      labelText: 'الأعمدة مفصولة بفاصلة *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'أضف عموداً واحداً على الأقل'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: rowCount,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'عدد الصفوف',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('عرضي'),
                          value: landscape,
                          onChanged: (v) =>
                              setDialogState(() => landscape = v),
                        ),
                      ),
                    ],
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
      final list = columns.text
          .split(RegExp(r'[,،]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await InventoryDb.instance.savePrintTemplate(
        id: (existing?['id'] as num?)?.toInt(),
        name: name.text,
        title: title.text,
        subtitle: subtitle.text,
        columns: list,
        rowCount: int.tryParse(rowCount.text.trim()) ?? 8,
        landscape: landscape,
      );
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  static List<String> _columnsOf(Map<String, Object?> template) {
    final raw = '${template['columns_json'] ?? ''}';
    final cleaned = raw.replaceAll('[', '').replaceAll(']', '');
    return cleaned
        .split(',')
        .map((e) => e.replaceAll('"', '').trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<void> _delete(Map<String, Object?> template) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف القالب؟'),
        content: Text('سيُحذف القالب «${template['name']}».'),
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
    if (confirmed != true) return;
    await InventoryDb.instance
        .deletePrintTemplate((template['id'] as num).toInt());
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('قوالب الطباعة')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
              children: [
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'قوالب النماذج الفارغة للطباعة (كشف جرد، سند تسليم…). '
                      'تقارير النظام تُطبع من شاشة التقارير، والمستندات من محرر المستند.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_templates.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                        'لا توجد قوالب. أضف قالباً وحدد أعمدته وعدد صفوفه.',
                        textAlign: TextAlign.center),
                  ),
                for (final template in _templates)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                          child: Icon(Icons.table_chart_outlined)),
                      title: Text('${template['title']}'),
                      subtitle: Text([
                        '${template['name']}',
                        '${_columnsOf(template).length} أعمدة',
                        '${template['row_count']} صفوف',
                        ((template['landscape'] as num?)?.toInt() ?? 0) == 1
                            ? 'عرضي'
                            : 'طولي',
                      ].join(' • ')),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'print') {
                            PrintService.printTemplate(template);
                          } else if (value == 'edit') {
                            _showForm(template);
                          } else {
                            _delete(template);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                              value: 'print', child: Text('طباعة')),
                          PopupMenuItem(
                              value: 'edit', child: Text('تعديل')),
                          PopupMenuItem(
                              value: 'delete', child: Text('حذف')),
                        ],
                      ),
                      onTap: () => PrintService.printTemplate(template),
                    ),
                  ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showForm(),
        icon: const Icon(Icons.add),
        label: const Text('قالب جديد'),
      ),
    );
  }
}
