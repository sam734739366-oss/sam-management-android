import 'package:flutter/material.dart';

import '../sync/sync_service.dart';

/// شاشة المزامنة: نسخ sam.db كاملة بين الأجهزة، ومزامنة Google Drive عند الإعداد.
/// [onChanged] يُستدعى بعد استيراد ناجح لتحديث بقية الشاشات.
class SyncScreen extends StatefulWidget {
  const SyncScreen({
    super.key,
    required this.onChanged,
    required this.onAutoSyncChanged,
  });

  final VoidCallback onChanged;

  /// يُستدعى عند تغيير إعدادات المزامنة التلقائية لإعادة تشغيل المؤقت.
  final VoidCallback onAutoSyncChanged;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  bool _busy = false;
  bool _autoEnabled = false;
  int _autoMinutes = 60;
  Map<String, int> _counts = const {};

  @override
  void initState() {
    super.initState();
    _loadAutoSync();
    _loadCounts();
  }

  Future<void> _loadAutoSync() async {
    final settings = await AutoSyncPrefs.load();
    if (!mounted) return;
    setState(() {
      _autoEnabled = settings.enabled;
      _autoMinutes = settings.intervalMinutes;
    });
  }

  Future<void> _loadCounts() async {
    try {
      final counts = await SyncService.instance.databaseCounts();
      if (!mounted) return;
      setState(() => _counts = counts);
    } catch (_) {}
  }

  Future<void> _saveAutoSync() async {
    await AutoSyncPrefs.save(
        enabled: _autoEnabled, intervalMinutes: _autoMinutes);
    widget.onAutoSyncChanged();
  }

  String _status = SyncService.instance.driveConfigured
      ? 'Google Drive مهيأ. المزامنة تنزل نسخة Drive الأحدث أو ترفع نسخة هذا الجهاز، حسب الأحدث.'
      : 'Google Drive غير مهيأ في هذه النسخة. التصدير والاستيراد اليدوي لملف sam.db يعملان.';

  Future<void> _run(String busyText, Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _status = busyText;
    });
    try {
      final result = await action();
      widget.onChanged();
      await _loadCounts();
      if (!mounted) return;
      setState(() => _status = result);
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _status = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'حدثت مشكلة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _countsLine {
    if (_counts.isEmpty) return 'جار قراءة إحصاءات قاعدة البيانات…';
    return 'الأصناف: ${_counts['items']} • المخازن: ${_counts['warehouses']} • '
        'الأطراف: ${_counts['parties']} • المستندات: ${_counts['documents']} • '
        'الحركات: ${_counts['moves']}';
  }

  @override
  Widget build(BuildContext context) {
    final svc = SyncService.instance;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'مزامنة البيانات',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'الحفظ المحلي يعمل دائماً دون إنترنت. ملف sam.db هو نفسه ملف '
          'برنامج الكمبيوتر: انسخه من الجهاز إلى الجهاز الآخر ويعمل مباشرة.',
        ),
        const SizedBox(height: 8),
        Text(_countsLine, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الحالة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 6),
                Text(_busy ? 'جار العمل…' : _status),
                if (_busy) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          title: const Text('مزامنة تلقائية'),
          subtitle: const Text(
              'تتزامن في الموعد المختار أثناء فتح التطبيق، وتُعاد المحاولة فور عودة الاتصال. تحتاج تسجيل دخول Google مسبقاً وإعداد Drive.'),
          value: _autoEnabled,
          onChanged: _busy
              ? null
              : (value) {
                  setState(() => _autoEnabled = value);
                  _saveAutoSync();
                },
        ),
        DropdownButtonFormField<int>(
          initialValue: _autoMinutes,
          decoration: const InputDecoration(
            labelText: 'تكرار المزامنة التلقائية',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 15, child: Text('كل 15 دقيقة')),
            DropdownMenuItem(value: 60, child: Text('كل ساعة')),
            DropdownMenuItem(value: 360, child: Text('كل 6 ساعات')),
            DropdownMenuItem(value: 1440, child: Text('كل يوم')),
          ],
          onChanged: _busy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() => _autoMinutes = value);
                  _saveAutoSync();
                },
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _run('جار المزامنة مع Google Drive…', () async {
                    return svc.syncWithDrive();
                  }),
          icon: const Icon(Icons.cloud_sync_outlined),
          label: const Text('مزامنة Google Drive الآن'),
        ),
        if (!svc.driveConfigured) ...[
          const SizedBox(height: 8),
          const Text(
            SyncService.notConfiguredMessage,
            style: TextStyle(fontSize: 13),
          ),
        ],
        const Divider(height: 32),
        const Text(
          'نسخ sam.db بين أندرويد والكمبيوتر',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        const Text(
          'التصدير يحفظ نسخة كاملة بكل الجداول (المستندات، الإنتاج، '
          'النفخ للغير، المستخدمين، الإعدادات). الاستيراد يستبدل قاعدة '
          'الجهاز الحالية بعد حفظ نسخة أمان منها.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run('جار تجهيز نسخة sam.db…', () async {
                    final saved = await svc.exportViaSaveDialog();
                    return saved
                        ? 'تم حفظ نسخة sam.db. افتحها في برنامج الكمبيوتر مباشرة.'
                        : 'تم إلغاء حفظ نسخة sam.db.';
                  }),
          icon: const Icon(Icons.save_outlined),
          label: const Text('تصدير نسخة sam.db للكمبيوتر'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run('بانتظار اختيار ملف sam.db…', () async {
                    final imported = await svc.pickAndImportSamDb();
                    if (!imported) return 'تم إلغاء الاستيراد.';
                    final counts = await svc.databaseCounts();
                    return 'اكتمل استيراد sam.db: ${counts['items']} صنف، '
                        '${counts['warehouses']} مخزن، ${counts['documents']} مستند، '
                        '${counts['moves']} حركة.';
                  }),
          icon: const Icon(Icons.folder_open_outlined),
          label: const Text('استيراد sam.db من الكمبيوتر'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run('جار حفظ ملف في مجلد التطبيق…', () async {
                    final file = await svc.writeExportFile();
                    return 'تم حفظ نسخة احتياطية في: ${file.path}';
                  }),
          icon: const Icon(Icons.backup_outlined),
          label: const Text('حفظ نسخة احتياطية داخلية'),
        ),
      ],
    );
  }
}
