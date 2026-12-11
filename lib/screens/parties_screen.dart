import 'package:flutter/material.dart';

import '../app/session.dart';
import '../db/inventory_db.dart';
import '../models/inventory_item.dart';

/// العملاء والموردون: نفس جدول parties في سطح المكتب.
class PartiesScreen extends StatefulWidget {
  const PartiesScreen({super.key});

  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  List<Party> _parties = [];
  bool _loading = true;
  String _search = '';
  String _type = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final parties = await InventoryDb.instance.getParties(
      search: _search,
      type: _type,
    );
    if (!mounted) return;
    setState(() {
      _parties = parties;
      _loading = false;
    });
  }

  Future<void> _showForm([Party? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final phone = TextEditingController(text: existing?.phone ?? '');
    final notes = TextEditingController(text: existing?.notes ?? '');
    var type = existing?.type ?? 'customer';
    var active = existing?.isActive ?? true;
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'طرف جديد' : 'تعديل الطرف'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'الاسم *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'اكتب اسم الطرف' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'الهاتف',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: type,
                    decoration: const InputDecoration(
                      labelText: 'النوع',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'customer', child: Text('عميل')),
                      DropdownMenuItem(value: 'supplier', child: Text('مورد')),
                      DropdownMenuItem(
                        value: 'both',
                        child: Text('عميل ومورد'),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => type = v ?? 'customer'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: notes,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('نشط'),
                    value: active,
                    onChanged: (v) => setDialogState(() => active = v),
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
      if (existing == null) {
        await InventoryDb.instance.addParty(
          name: name.text,
          phone: phone.text,
          type: type,
          notes: notes.text,
          isActive: active,
        );
      } else {
        await InventoryDb.instance.updateParty(
          Party(
            id: existing.id,
            name: name.text,
            phone: phone.text,
            type: type,
            notes: notes.text,
            isActive: active,
          ),
        );
      }
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _delete(Party party) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الطرف؟'),
        content: Text(
          'سيُحذف «${party.name}» نهائياً إن لم يكن مرتبطاً بمستندات.',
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
    if (confirmed != true) return;
    try {
      await InventoryDb.instance.deleteParty(party.id);
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('العملاء والموردون'),
        actions: [
          IconButton(
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'ابحث بالاسم أو الهاتف…',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) {
                    _search = v;
                    _reload();
                  },
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: '', label: Text('الكل')),
                    ButtonSegment(value: 'customer', label: Text('عملاء')),
                    ButtonSegment(value: 'supplier', label: Text('موردون')),
                  ],
                  selected: {_type},
                  onSelectionChanged: (v) {
                    setState(() => _type = v.first);
                    _reload();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _parties.isEmpty
                ? const Center(child: Text('لا توجد أطراف مطابقة.'))
                : RefreshIndicator(
                    onRefresh: _reload,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                      itemCount: _parties.length,
                      itemBuilder: (context, index) {
                        final party = _parties[index];
                        return Card(
                          child: ListTile(
                            enabled: party.isActive,
                            leading: CircleAvatar(
                              child: Icon(
                                party.type == 'supplier'
                                    ? Icons.local_shipping_outlined
                                    : Icons.person_outline,
                              ),
                            ),
                            title: Text(party.name),
                            subtitle: Text(
                              [
                                party.typeLabel,
                                if (party.phone.isNotEmpty) party.phone,
                                if (!party.isActive) 'موقوف',
                                if (party.notes.isNotEmpty) party.notes,
                              ].join(' • '),
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'edit') {
                                  _showForm(party);
                                } else {
                                  _delete(party);
                                }
                              },
                              itemBuilder: (context) => [
                                if (SamSession.can('edit'))
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('تعديل'),
                                  ),
                                if (SamSession.can('delete'))
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('حذف'),
                                  ),
                              ],
                            ),
                            onTap: () => _showForm(party),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: SamSession.can('add')
          ? FloatingActionButton.extended(
              onPressed: () => _showForm(),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('طرف جديد'),
            )
          : null,
    );
  }
}
