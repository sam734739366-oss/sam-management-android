import 'package:flutter/material.dart';

import '../app/session.dart';
import '../db/inventory_db.dart';
import '../models/sam_doc.dart';
import 'document_editor_screen.dart';
import '../app/app_theme.dart';
import 'item_history_screen.dart';

/// لوحة التحكم: إحصاءات المخزون والمستندات وآخر العمليات.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.refreshSignal});

  /// تتغير قيمته بعد حفظ مستند أو مزامنة فيُعاد تحميل البيانات فوراً.
  final ValueNotifier<int> refreshSignal;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, Object?> _stats = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.refreshSignal.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    widget.refreshSignal.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final stats = await InventoryDb.instance.dashboardStats();
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _loading = false;
    });
  }

  Future<void> _openDoc(int id, String kind) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DocumentEditorScreen(
          kind: kind,
          documentId: id,
          readOnly: !SamSession.can('edit'),
        ),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lowStock = (_stats['lowStock'] as List? ?? const [])
        .cast<Map<String, Object?>>();
    final recent = (_stats['recentDocuments'] as List? ?? const [])
        .cast<Map<String, Object?>>();
    final user = SamSession.user;

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.inventory_2_outlined, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'أهلاً ${user?.displayName ?? ''}',
                          style: const TextStyle(fontSize: 14),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'لوحة تحكم SAM',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'المخزون الجيد: ${_stats['good'] ?? 0} قطعة • '
                          'التالف: ${_stats['defect'] ?? 0} قطعة',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatChip(
                  icon: Icons.category_outlined,
                  label: 'أصناف',
                  value: '${_stats['items'] ?? 0}',
                ),
                _StatChip(
                  icon: Icons.warehouse_outlined,
                  label: 'مخازن',
                  value: '${_stats['warehouses'] ?? 0}',
                ),
                _StatChip(
                  icon: Icons.people_outline,
                  label: 'أطراف',
                  value: '${_stats['parties'] ?? 0}',
                ),
                _StatChip(
                  icon: Icons.description_outlined,
                  label: 'مستندات',
                  value: '${_stats['documents'] ?? 0}',
                ),
                _StatChip(
                  icon: Icons.local_shipping_outlined,
                  label: 'دفعات عملاء',
                  value: '${_stats['tolling'] ?? 0}',
                ),
                _StatChip(
                  icon: Icons.inventory_outlined,
                  label: 'خام العملاء',
                  value: '${_stats['customer'] ?? 0}',
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'أصناف تحت حد التنبيه أو نافدة',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            if (lowStock.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'كل الأصناف فوق حد التنبيه.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              for (final row in lowStock)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber_outlined),
                    title: Text('${row['code']} — ${row['name']}'),
                    subtitle: Text(
                      'المتبقي: ${row['balance']} ${row['base_unit']}'
                      '${((row['min_good_alert'] as num?)?.toInt() ?? 0) > 0 ? ' • حد التنبيه: ${row['min_good_alert']}' : ''}',
                    ),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ItemHistoryScreen(
                            itemId: (row['id'] as num).toInt(),
                          ),
                        ),
                      );
                      _reload();
                    },
                  ),
                ),
            const SizedBox(height: 18),
            const Text(
              'آخر المستندات',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            if (recent.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'لا توجد مستندات بعد.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              for (final doc in recent)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: docKindColor('${doc['kind']}')
                          .withValues(alpha: 0.14),
                      child: Text(
                        '${doc['kind']}'.isEmpty
                            ? '؟'
                            : samDocKindLabel('${doc['kind']}')
                                  .characters
                                  .first,
                        style: TextStyle(
                          color: docKindColor('${doc['kind']}'),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text('${doc['doc_no']}'),
                    subtitle: Text(
                      [
                        samDocKindLabel('${doc['kind']}'),
                        '${doc['doc_date']}',
                        if ('${doc['partyName'] ?? ''}'.isNotEmpty)
                          '${doc['partyName']}',
                        '${doc['pieces']} قطعة',
                      ].join(' • '),
                    ),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () =>
                        _openDoc((doc['id'] as num).toInt(), '${doc['kind']}'),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11)),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
