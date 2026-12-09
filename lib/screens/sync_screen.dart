import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../sync/desktop_converter.dart';
import '../sync/sync_service.dart';

/// شاشة المزامنة: تصدير واستيراد ملف محلي، ومزامنة Google Drive عند الإعداد.
/// [onChanged] يُستدعى بعد استيراد ناجح لتحديث شاشة الرصيد.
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

  @override
  void initState() {
    super.initState();
    _loadAutoSync();
  }

  Future<void> _loadAutoSync() async {
    final settings = await AutoSyncPrefs.load();
    if (!mounted) return;
    setState(() {
      _autoEnabled = settings.enabled;
      _autoMinutes = settings.intervalMinutes;
    });
  }

  Future<void> _saveAutoSync() async {
    await AutoSyncPrefs.save(
        enabled: _autoEnabled, intervalMinutes: _autoMinutes);
    widget.onAutoSyncChanged();
  }
  String _status = SyncService.instance.driveConfigured
      ? 'Google Drive مهيأ: المزامنة الآن ستنزل ملف Drive وتدمجه ثم ترفع الحالي.'
      : 'Google Drive غير مهيأ بعد في هذه النسخة التجريبية.';

  Future<void> _run(String busyText, Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _status = busyText;
    });
    try {
      final result = await action();
      widget.onChanged();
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
          'الحفظ المحلي يعمل دائماً دون إنترنت. ملف المزامنة يحتوي '
          'الأصناف والمخازن وكل الحركات، ويُدمج عند الاستيراد دون تكرار '
          'حركات سبق حفظها على جهاز آخر.',
        ),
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
                    final message = await svc.syncWithDrive();
                    return message;
                  }),
          icon: const Icon(Icons.cloud_sync_outlined),
          label: const Text('مزامنة Google Drive الآن'),
        ),
        const SizedBox(height: 8),
        Text(
          svc.driveConfigured
              ? 'تسجيل الدخول بحساب Google مطلوب عند أول مزامنة، والملف يحفظ في مجلد التطبيق الخاص داخل Drive.'
              : SyncService.notConfiguredMessage,
          style: const TextStyle(fontSize: 13),
        ),
        const Divider(height: 32),
        const Text(
          'توافق sam.db مع برنامج الكمبيوتر',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        const Text(
          'تصدير نسخة أندرويد بصيغة قاعدة سطح المكتب sam.db لفتحها في '
          'برنامج الكمبيوتر، أو استيراد نسخة sam.db من الكمبيوتر هنا. '
          'الحركات المستوردة لا تتكرر عند إعادة استيراد نفس الملف.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run('جار تجهيز نسخة sam.db…', () async {
                    final saved =
                        await DesktopConverter.instance.exportViaSaveDialog();
                    return saved
                        ? 'تم حفظ نسخة sam.db. يمكن فتحها في برنامج الكمبيوتر.'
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
                    final count = await DesktopConverter.instance
                        .pickAndImportFromDesktop();
                    return 'اكتمل استيراد sam.db: أُضيفت $count حركة جديدة، '
                        'مع دمج المخازن والأصناف بالكود.';
                  }),
          icon: const Icon(Icons.folder_open_outlined),
          label: const Text('استيراد sam.db من الكمبيوتر'),
        ),
        const Divider(height: 32),
        const Text(
          'ملف مزامنة يدوي (بدون إعداد Google Cloud)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        const Text(
          'صدّر الملف واحفظه في Google Drive من تطبيق Drive أو أي تطبيق ملفات، '
          'ثم استورده في الجهاز الآخر. عند فتح الملف من Drive اختره هنا '
          'بزر الاستيراد.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run('جار تصدير ملف المزامنة…', () async {
                    final file = await svc.writeExportFile();
                    return 'تم حفظ ملف المزامنة في: ${file.path}';
                  }),
          icon: const Icon(Icons.upload_file_outlined),
          label: const Text('تصدير ملف المزامنة'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run('جار نسخ ملف المزامنة…', () async {
                    final json = await svc.exportJson();
                    await Clipboard.setData(ClipboardData(text: json));
                    return 'تم نسخ ملف المزامنة إلى الحافظة. يمكنك لصقه في ملف نصي وحفظه في Google Drive.';
                  }),
          icon: const Icon(Icons.copy_outlined),
          label: const Text('نسخ ملف المزامنة'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run('بانتظار اختيار ملف…', () async {
                    final counts = await svc.pickAndImport();
                    return 'اكتمل الاستيراد: ${counts.items} صنف، '
                        '${counts.warehouses} مخزن، ${counts.movements} حركة جديدة.';
                  }),
          icon: const Icon(Icons.download_outlined),
          label: const Text('استيراد ملف مزامنة'),
        ),
      ],
    );
  }
}
