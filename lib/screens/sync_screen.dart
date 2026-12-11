import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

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
  static const _info = MethodChannel('sam/app_info');

  bool _busy = false;
  bool _autoEnabled = false;
  int _autoMinutes = 60;
  Map<String, int> _counts = const {};
  bool _driveReady = false;
  String _status = 'جار فحص إعداد Google Drive…';
  final _clientId = TextEditingController();
  String _sha1 = '';
  String _packageName = '';
  bool _showGuide = false;

  @override
  void initState() {
    super.initState();
    _loadAutoSync();
    _loadCounts();
    _loadDriveState();
  }

  @override
  void dispose() {
    _clientId.dispose();
    super.dispose();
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

  Future<void> _loadDriveState() async {
    final svc = SyncService.instance;
    await svc.loadCachedAccount();
    final ready = await svc.isDriveConfigured();
    final id = await svc.clientId();
    var sha1 = '';
    var packageName = '';
    try {
      final info = await PackageInfo.fromPlatform();
      packageName = info.packageName;
    } catch (_) {}
    try {
      sha1 = await _info.invokeMethod<String>('signingSha1') ?? '';
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _driveReady = ready;
      _clientId.text = id;
      _sha1 = sha1;
      _packageName = packageName;
      _status = ready
          ? 'Google Drive مهيأ. المزامنة تنزل نسخة Drive الأحدث أو ترفع نسخة '
                'هذا الجهاز، حسب الأحدث.'
          : 'Google Drive يحتاج إعداداً لمرة واحدة من حسابك. خطواته بالأسفل.';
    });
  }

  Future<void> _saveAutoSync() async {
    await AutoSyncPrefs.save(
      enabled: _autoEnabled,
      intervalMinutes: _autoMinutes,
    );
    widget.onAutoSyncChanged();
  }

  Future<void> _saveClientId() async {
    await SyncService.instance.saveClientId(_clientId.text);
    await _loadDriveState();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم حفظ إعداد Google. اضغط «دخول ومزامنة» لتفعيله.'),
      ),
    );
  }

  Future<void> _signOut() async {
    await SyncService.instance.signOutDrive();
    if (!mounted) return;
    setState(() {
      _status = 'تم تسجيل الخروج من Google Drive على هذا الجهاز.';
    });
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('تم نسخ $label.')));
  }

  Future<void> _run(String busyText, Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _status = busyText;
    });
    try {
      final result = await action();
      widget.onChanged();
      await _loadCounts();
      await _loadDriveState();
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
                if (svc.signedInEmail != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'الحساب: ${svc.signedInEmail}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          title: const Text('مزامنة تلقائية'),
          subtitle: const Text(
            'تتزامن في الموعد المختار أثناء فتح التطبيق، وتُعاد المحاولة فور عودة الاتصال. تحتاج تسجيل دخول Google مسبقاً.',
          ),
          value: _autoEnabled,
          onChanged: _busy
              ? null
              : (value) {
                  setState(() => _autoEnabled = value);
                  _saveAutoSync();
                },
        ),
        DropdownButtonFormField<int>(
          isExpanded: true,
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
          label: const Text('دخول ومزامنة Google Drive الآن'),
        ),
        if (svc.signedInEmail != null) ...[
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _busy ? null : _signOut,
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('تسجيل الخروج من Drive'),
          ),
        ],
        const SizedBox(height: 10),
        _driveSetupCard(context),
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

  Widget _driveSetupCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.settings_suggest_outlined,
                  color: Color(0xFF0F766E),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'إعداد Google Drive مرة واحدة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                if (_driveReady)
                  const Icon(Icons.check_circle, color: Color(0xFF15803D)),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'كل حساب Google يزامن أجهزته فقط. المطلوب من صاحب التطبيق إنشاء '
              'عميل OAuth في Google Cloud مرة واحدة، ثم لصق معرفه هنا. لا '
              'يُحتاج إعادة بناء التطبيق.',
              style: TextStyle(fontSize: 12.5, height: 1.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _clientId,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'معرف عميل الويب (Web client ID)',
                hintText: 'xxxxx.apps.googleusercontent.com',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _saveClientId,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('حفظ الإعداد'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _kv(
              'اسم الحزمة',
              _packageName.isEmpty ? '…' : _packageName,
              copyLabel: 'اسم الحزمة',
              valueToCopy: _packageName,
            ),
            const SizedBox(height: 6),
            _kv(
              'بصمة التوقيع SHA-1',
              _sha1.isEmpty ? '…' : _sha1,
              copyLabel: 'بصمة SHA-1',
              valueToCopy: _sha1,
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () => setState(() => _showGuide = !_showGuide),
              icon: Icon(
                _showGuide ? Icons.expand_less : Icons.expand_more,
                size: 18,
              ),
              label: Text(_showGuide ? 'إخفاء الخطوات' : 'عرض خطوات الإعداد'),
            ),
            if (_showGuide) ...[
              const SizedBox(height: 4),
              const Text(
                '1) افتح console.cloud.google.com وأنشئ مشروعاً.\n'
                '2) فعّل Google Drive API من مكتبة الواجهات.\n'
                '3) شاشة الموافقة OAuth: أضف بريدك كحساب اختبار.\n'
                '4) بيانات الدخول: أنشئ «OAuth client ID» نوع Android باسم الحزمة '
                'وبصمة SHA-1 أعلاه.\n'
                '5) أنشئ عميلاً آخر نوع Web application، وانسخ معرفه هنا.',
                style: TextStyle(fontSize: 12.5, height: 1.6),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kv(
    String label,
    String value, {
    required String copyLabel,
    required String valueToCopy,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF5A7078)),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'نسخ',
          onPressed: valueToCopy.isEmpty
              ? null
              : () => _copy(valueToCopy, copyLabel),
          icon: const Icon(Icons.copy, size: 16),
        ),
      ],
    );
  }
}
