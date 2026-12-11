import 'package:flutter/material.dart';

import '../app/session.dart';
import '../db/inventory_db.dart';
import 'fiscal_screen.dart';
import 'templates_screen.dart';
import 'update_dialog.dart';
import 'users_screen.dart';

/// الإعدادات: بيانات الشركة، المستخدمون، السنوات المالية، قوالب الطباعة،
/// وكلمة المرور. كل القيم في جدول settings نفسه المستخدم في سطح المكتب.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _company = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _currency = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _company.dispose();
    _phone.dispose();
    _address.dispose();
    _currency.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await InventoryDb.instance.getAllSettings();
    if (!mounted) return;
    setState(() {
      _company.text = settings['company_name'] ?? '';
      _phone.text = settings['company_phone'] ?? '';
      _address.text = settings['company_address'] ?? '';
      _currency.text = settings['currency'] ?? 'ريال يمني';
      _loading = false;
    });
  }

  Future<void> _saveCompany() async {
    setState(() => _saving = true);
    try {
      await InventoryDb.instance.setSetting(
        'company_name',
        _company.text.trim(),
      );
      await InventoryDb.instance.setSetting(
        'company_phone',
        _phone.text.trim(),
      );
      await InventoryDb.instance.setSetting(
        'company_address',
        _address.text.trim(),
      );
      await InventoryDb.instance.setSetting('currency', _currency.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم حفظ بيانات الشركة.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    final oldPassword = TextEditingController();
    final newPassword = TextEditingController();
    final confirm = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تغيير كلمة المرور'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: oldPassword,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'كلمة المرور الحالية',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => v == null || v.isEmpty ? 'مطلوبة' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: newPassword,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'كلمة المرور الجديدة',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    v == null || v.length < 6 ? '6 أحرف على الأقل' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: confirm,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'تأكيد كلمة المرور',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    v != newPassword.text ? 'التأكيد لا يطابق' : null,
              ),
            ],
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
            child: const Text('تغيير'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    try {
      final user = SamSession.user!;
      await InventoryDb.instance.changePassword(
        userId: user.id,
        oldPassword: oldPassword.text,
        newPassword: newPassword.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await SamSession.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = SamSession.user;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.account_circle_outlined),
                    ),
                    title: Text(user?.displayName ?? ''),
                    subtitle: Text(
                      user?.isAdmin == true
                          ? 'مدير النظام — كل الصلاحيات'
                          : 'مستخدم — ${user?.screens.length ?? 0} شاشات',
                    ),
                    trailing: TextButton(
                      onPressed: _changePassword,
                      child: const Text('كلمة المرور'),
                    ),
                  ),
                ),
                if (user?.isAdmin == true) ...[
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.people_outline),
                          title: const Text('المستخدمون والصلاحيات'),
                          subtitle: const Text(
                            'إضافة مستخدم، تحديد الشاشات وصلاحيات العرض والإضافة والتعديل والحذف',
                          ),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const UsersScreen(),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.calendar_month_outlined),
                          title: const Text('السنوات المالية'),
                          subtitle: const Text('فترات الترقيم والترحيل السنوي'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const FiscalScreen(),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.table_chart_outlined),
                          title: const Text('قوالب الطباعة'),
                          subtitle: const Text('نماذج فارغة بأعمدة وصفوف'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const TemplatesScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.system_update_alt),
                    title: const Text('فحص التحديثات'),
                    subtitle: const Text(
                      'يتحقق من إصدار جديد على GitHub وينزّله ويثبّته من داخل التطبيق',
                    ),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => UpdateDialog.open(context),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'بيانات الشركة',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _company,
                  decoration: const InputDecoration(
                    labelText: 'اسم الشركة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'الهاتف',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _address,
                  decoration: const InputDecoration(
                    labelText: 'العنوان',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _currency,
                  decoration: const InputDecoration(
                    labelText: 'العملة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _saving ? null : _saveCompany,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('حفظ بيانات الشركة'),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout),
                  label: const Text('تسجيل الخروج'),
                ),
              ],
            ),
    );
  }
}
