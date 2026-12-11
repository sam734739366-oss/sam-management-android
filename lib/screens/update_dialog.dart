import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/update_service.dart';

/// نافذة فحص التحديثات وتنزيلها وتثبيتها من داخل التطبيق.
/// تُفتح من أيقونة التحديث في الشريط العلوي أو من الإعدادات.
class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key});

  static Future<void> open(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const UpdateDialog(),
    );
  }

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

enum _Phase { checking, upToDate, available, downloading, ready, error }

class _UpdateDialogState extends State<UpdateDialog> {
  _Phase _phase = _Phase.checking;
  String _currentVersion = '';
  UpdateInfo? _update;
  String _error = '';
  double _progress = 0;
  int _received = 0;
  int _total = 0;
  File? _apk;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _phase = _Phase.checking;
      _error = '';
    });
    final info = await PackageInfo.fromPlatform();
    _currentVersion = info.version;
    try {
      final update = await UpdateService.checkForUpdate();
      if (!mounted) return;
      setState(() {
        _update = update;
        _phase = update == null ? _Phase.upToDate : _Phase.available;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e'.replaceFirst('FormatException: ', '');
        _phase = _Phase.error;
      });
    }
  }

  Future<void> _download() async {
    final update = _update;
    if (update == null) return;
    setState(() {
      _phase = _Phase.downloading;
      _progress = 0;
      _received = 0;
      _total = update.apkSize;
    });
    try {
      final file = await UpdateService.download(
        update,
        onProgress: (progress, received, total) {
          if (!mounted) return;
          setState(() {
            _progress = progress.clamp(0, 1);
            _received = received;
            _total = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _apk = file;
        _phase = _Phase.ready;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e'.replaceFirst('FormatException: ', '');
        _phase = _Phase.error;
      });
    }
  }

  Future<void> _install() async {
    final apk = _apk;
    if (apk == null) return;
    final message = await UpdateService.install(apk);
    if (!mounted) return;
    if (message != null) {
      setState(() {
        _error = message;
        _phase = _Phase.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.system_update_alt, color: Colors.teal),
          const SizedBox(width: 8),
          const Expanded(child: Text('تحديث التطبيق')),
          IconButton(
            tooltip: 'إغلاق',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(child: _content(context)),
      ),
      actions: _actions(context),
    );
  }

  Widget _content(BuildContext context) {
    switch (_phase) {
      case _Phase.checking:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 18),
          child: Row(
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('جارٍ فحص الإصدارات على GitHub…')),
            ],
          ),
        );
      case _Phase.upToDate:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.verified_outlined, color: Color(0xFF15803D)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'التطبيق محدث إلى آخر إصدار.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'الإصدار الحالي: $_currentVersion',
              style: const TextStyle(fontSize: 13),
            ),
          ],
        );
      case _Phase.available:
        final update = _update!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'إصدار جديد متاح: ${update.version}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'الحالي $_currentVersion • الحجم ${UpdateService.formatBytes(update.apkSize)}',
              style: const TextStyle(fontSize: 12.5, color: Colors.black54),
            ),
            if (update.notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6FAF8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFD3E2DC)),
                ),
                child: Text(
                  update.notes,
                  style: const TextStyle(fontSize: 12.5, height: 1.5),
                ),
              ),
            ],
          ],
        );
      case _Phase.downloading:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'جارٍ تنزيل التحديث…',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: _progress == 0 ? null : _progress,
              minHeight: 8,
              borderRadius: BorderRadius.circular(6),
            ),
            const SizedBox(height: 8),
            Text(
              '${(_progress * 100).toStringAsFixed(0)}% • '
              '${UpdateService.formatBytes(_received)} من '
              '${UpdateService.formatBytes(_total)}',
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 6),
            const Text(
              'أبقِ التطبيق مفتوحاً حتى ينتهي التنزيل.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        );
      case _Phase.ready:
        final apk = _apk;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.download_done, color: Color(0xFF15803D)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'اكتمل التنزيل.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              apk == null
                  ? ''
                  : 'الملف: ${apk.path.split(Platform.pathSeparator).last}',
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 8),
            const Text(
              'اضغط «تثبيت الآن». إذا ظهر تحذير أندرويد، اسمح للتطبيق بتثبيت '
              'التطبيقات من الإعدادات ثم أعد المحاولة.',
              style: TextStyle(fontSize: 12, height: 1.5),
            ),
          ],
        );
      case _Phase.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.error_outline, color: Color(0xFFB91C1C)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تعذر إكمال الفحص أو التنزيل.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(_error, style: const TextStyle(fontSize: 12.5)),
          ],
        );
    }
  }

  List<Widget> _actions(BuildContext context) {
    switch (_phase) {
      case _Phase.checking:
        return [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
        ];
      case _Phase.upToDate:
        return [
          TextButton(onPressed: _check, child: const Text('فحص مرة أخرى')),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('تم'),
          ),
        ];
      case _Phase.available:
        return [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('لاحقاً'),
          ),
          FilledButton.icon(
            onPressed: _download,
            icon: const Icon(Icons.download, size: 18),
            label: const Text('تنزيل وتثبيت'),
          ),
        ];
      case _Phase.downloading:
        return [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إخفاء'),
          ),
        ];
      case _Phase.ready:
        return [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('لاحقاً'),
          ),
          FilledButton.icon(
            onPressed: _install,
            icon: const Icon(Icons.install_mobile, size: 18),
            label: const Text('تثبيت الآن'),
          ),
        ];
      case _Phase.error:
        return [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
          FilledButton(onPressed: _check, child: const Text('إعادة المحاولة')),
        ];
    }
  }
}
