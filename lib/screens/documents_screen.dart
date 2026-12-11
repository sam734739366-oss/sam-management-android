import 'package:flutter/material.dart';

import '../app/app_theme.dart';
import '../app/session.dart';
import '../db/inventory_db.dart';
import '../models/sam_doc.dart';
import 'document_editor_screen.dart';

/// قائمة المستندات مع تصفية حسب النوع والبحث والتاريخ.
/// تُستخدم أيضاً داخل شاشة الإنتاج بنوع ثابت (صرف/استلام).
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({
    super.key,
    this.fixedKind,
    this.showKindPicker = true,
    this.showAppBar = true,
  });

  final String? fixedKind;

  /// إظهار زر اختيار النوع عند إنشاء مستند جديد.
  final bool showKindPicker;

  /// إخفاؤه عند تضمين الشاشة داخل تبويبات الإنتاج.
  final bool showAppBar;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  List<Map<String, Object?>> _docs = [];
  bool _loading = true;
  String _search = '';
  String _kind = '';
  String _from = '';
  String _to = '';

  @override
  void initState() {
    super.initState();
    _kind = widget.fixedKind ?? '';
    _reload();
  }

  Future<void> _reload() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final docs = await InventoryDb.instance.listDocuments(
      kind: _kind,
      search: _search,
      from: _from,
      to: _to,
    );
    if (!mounted) return;
    setState(() {
      _docs = docs;
      _loading = false;
    });
  }

  Future<void> _pickDate({required bool from}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    final text = picked.toIso8601String().substring(0, 10);
    setState(() {
      if (from) {
        _from = text;
      } else {
        _to = text;
      }
    });
    _reload();
  }

  Future<void> _openEditor([String? kind, int? id]) async {
    final selectedKind = kind ?? (_kind.isNotEmpty ? _kind : null);
    if (selectedKind == null) {
      if (!widget.showKindPicker) return;
      final picked = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(
                title: Text(
                  'اختر نوع المستند',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              for (final docKind in samDocKinds)
                ListTile(
                  leading: Icon(_iconOf(docKind.key)),
                  title: Text(docKind.ar),
                  subtitle: Text('بادئة ${docKind.prefix}'),
                  onTap: () => Navigator.pop(context, docKind.key),
                ),
            ],
          ),
        ),
      );
      if (picked == null) return;
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => DocumentEditorScreen(kind: picked)),
      );
      _reload();
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DocumentEditorScreen(
          kind: selectedKind,
          documentId: id,
          readOnly: id != null && !SamSession.can('edit'),
        ),
      ),
    );
    _reload();
  }

  static IconData _iconOf(String kind) {
    switch (kind) {
      case 'purchase':
        return Icons.shopping_cart_outlined;
      case 'sale':
        return Icons.point_of_sale_outlined;
      case 'sale_return':
        return Icons.assignment_return_outlined;
      case 'purchase_return':
        return Icons.keyboard_return;
      case 'transfer':
        return Icons.swap_horiz;
      case 'prod_receipt':
        return Icons.precision_manufacturing_outlined;
      case 'prod_issue':
        return Icons.outbox_outlined;
      case 'gate_in':
        return Icons.login;
      case 'gate_out':
        return Icons.logout;
      case 'adjustment':
        return Icons.tune;
      case 'tolling_in':
        return Icons.local_shipping_outlined;
      default:
        return Icons.description_outlined;
    }
  }

  Future<void> _delete(Map<String, Object?> doc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المستند؟'),
        content: Text(
          'سيُحذف المستند ${doc['doc_no']} مع كل أسطره وحركاته المخزنية نهائياً.',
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
      await InventoryDb.instance.deleteDocument((doc['id'] as num).toInt());
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _showKindCounts() async {
    final counts = await InventoryDb.instance.documentKindCounts();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'عدد المستندات حسب النوع',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            for (final kind in samDocKinds)
              ListTile(
                leading: Icon(_iconOf(kind.key)),
                title: Text(kind.ar),
                trailing: Text('${counts[kind.key] ?? 0}'),
                onTap: () {
                  Navigator.pop(context);
                  setState(() => _kind = kind.key);
                  _reload();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = SamSession.can('add');
    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(
                widget.fixedKind != null
                    ? samDocKindLabel(widget.fixedKind)
                    : 'العمليات والمستندات',
              ),
              actions: [
                IconButton(
                  tooltip: 'أعداد المستندات',
                  onPressed: _showKindCounts,
                  icon: const Icon(Icons.bar_chart_outlined),
                ),
                IconButton(
                  tooltip: 'تحديث',
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'ابحث برقم المستند أو الرقم الخارجي أو الطرف…',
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
                if (widget.fixedKind == null) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _kind,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'النوع',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('الكل')),
                      for (final kind in samDocKinds)
                        DropdownMenuItem(
                          value: kind.key,
                          child: Text(kind.ar, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() => _kind = v ?? '');
                      _reload();
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(from: true),
                        icon: const Icon(Icons.event, size: 18),
                        label: Text(
                          _from.isEmpty ? 'من تاريخ' : _from,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(from: false),
                        icon: const Icon(Icons.event_available, size: 18),
                        label: Text(
                          _to.isEmpty ? 'إلى تاريخ' : _to,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (_from.isNotEmpty || _to.isNotEmpty)
                      IconButton(
                        tooltip: 'مسح التواريخ',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setState(() {
                            _from = '';
                            _to = '';
                          });
                          _reload();
                        },
                        icon: const Icon(Icons.clear),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _docs.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'لا توجد مستندات مطابقة.\nأضف مستنداً جديداً بالزر بالأسفل.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _reload,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                      itemCount: _docs.length,
                      itemBuilder: (context, index) {
                        final doc = _docs[index];
                        final pieces =
                            (doc['totalPieces'] as num?)?.toInt() ?? 0;
                        final party = '${doc['partyName'] ?? ''}'.trim();
                        final external = '${doc['external_no'] ?? ''}'.trim();
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: docKindColor(
                                '${doc['kind'] ?? ''}',
                              ).withValues(alpha: 0.14),
                              child: Icon(
                                _iconOf('${doc['kind'] ?? ''}'),
                                size: 20,
                                color: docKindColor('${doc['kind'] ?? ''}'),
                              ),
                            ),
                            title: Text(
                              '${doc['doc_no'] ?? ''}'
                              '${external.isEmpty ? '' : ' • $external'}',
                            ),
                            subtitle: Text(
                              [
                                samDocKindLabel('${doc['kind'] ?? ''}'),
                                '${doc['doc_date'] ?? ''}',
                                if (party.isNotEmpty) party,
                                if (pieces > 0) '$pieces قطعة',
                                if ('${doc['invoice_value'] ?? ''}'
                                    .trim()
                                    .isNotEmpty)
                                  '${doc['invoice_value']}',
                              ].join(' • '),
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'edit') {
                                  _openEditor(
                                    '${doc['kind']}',
                                    _intOf(doc['id']),
                                  );
                                } else if (value == 'delete') {
                                  _delete(doc);
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text(
                                    SamSession.can('edit')
                                        ? 'فتح / تعديل'
                                        : 'عرض المستند',
                                  ),
                                ),
                                if (SamSession.can('delete'))
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('حذف'),
                                  ),
                              ],
                            ),
                            onTap: () => _openEditor(
                              '${doc['kind']}',
                              _intOf(doc['id']),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: canAdd
          ? FloatingActionButton.extended(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('مستند جديد'),
            )
          : null,
    );
  }

  static int _intOf(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
}
