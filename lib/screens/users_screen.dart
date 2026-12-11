import 'package:flutter/material.dart';

import '../db/inventory_db.dart';
import '../models/inventory_item.dart';

/// إدارة المستخدمين والصلاحيات — نفس جدول users وscrypt في سطح المكتب.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<SamUser> _users = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final users = await InventoryDb.instance.listUsers();
    if (!mounted) return;
    setState(() {
      _users = users;
      _loading = false;
    });
  }

  Future<void> _showForm([SamUser? existing]) async {
    final username = TextEditingController(text: existing?.username ?? '');
    final fullName = TextEditingController(text: existing?.fullName ?? '');
    final password = TextEditingController();
    var role = existing?.role ?? 'user';
    var active = existing?.isActive ?? true;
    final screens = <String>{...existing?.screens ?? samAllScreens};
    final perms = <String, bool>{
      for (final key in samPermLabels.keys)
        key: existing?.perms[key] ?? (existing == null),
    };
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'مستخدم جديد' : 'تعديل المستخدم'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: username,
                      decoration: const InputDecoration(
                        labelText: 'اسم المستخدم *',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'اسم المستخدم مطلوب'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: fullName,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الكامل',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: password,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: existing == null
                            ? 'كلمة المرور *'
                            : 'كلمة مرور جديدة (اتركها فارغة للإبقاء)',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (existing == null && (v == null || v.length < 6)) {
                          return '6 أحرف على الأقل';
                        }
                        if (v != null && v.isNotEmpty && v.length < 6) {
                          return '6 أحرف على الأقل';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: role,
                            decoration: const InputDecoration(
                              labelText: 'الدور',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'admin',
                                child: Text('مدير'),
                              ),
                              DropdownMenuItem(
                                value: 'user',
                                child: Text('مستخدم'),
                              ),
                            ],
                            onChanged: (v) =>
                                setDialogState(() => role = v ?? 'user'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('نشط'),
                            value: active,
                            onChanged: (v) => setDialogState(() => active = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'الشاشات المسموحة',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        for (final screen in samAllScreens)
                          FilterChip(
                            label: Text(samScreenLabels[screen] ?? screen),
                            selected:
                                role == 'admin' || screens.contains(screen),
                            onSelected: role == 'admin'
                                ? null
                                : (selected) {
                                    setDialogState(() {
                                      if (selected) {
                                        screens.add(screen);
                                      } else {
                                        screens.remove(screen);
                                      }
                                    });
                                  },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'الصلاحيات',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        for (final entry in samPermLabels.entries)
                          FilterChip(
                            label: Text(entry.value),
                            selected:
                                role == 'admin' || (perms[entry.key] ?? false),
                            onSelected: role == 'admin'
                                ? null
                                : (selected) => setDialogState(
                                    () => perms[entry.key] = selected,
                                  ),
                          ),
                      ],
                    ),
                  ],
                ),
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
      await InventoryDb.instance.saveUser(
        id: existing?.id,
        username: username.text,
        fullName: fullName.text,
        role: role,
        isActive: active,
        screens: screens.toList(),
        perms: perms,
        password: password.text.isEmpty ? null : password.text,
      );
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _delete(SamUser user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المستخدم؟'),
        content: Text('سيُحذف المستخدم «${user.username}» نهائياً.'),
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
      await InventoryDb.instance.deleteUser(user.id);
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المستخدمون والصلاحيات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
              itemCount: _users.length,
              itemBuilder: (context, index) {
                final user = _users[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Icon(
                        user.isAdmin
                            ? Icons.admin_panel_settings_outlined
                            : Icons.person_outline,
                      ),
                    ),
                    title: Text('${user.displayName} (${user.username})'),
                    subtitle: Text(
                      [
                        user.isAdmin ? 'مدير' : 'مستخدم',
                        if (!user.isActive) 'موقوف',
                        if (user.lastLogin.isNotEmpty)
                          'آخر دخول: ${user.lastLogin}',
                      ].join(' • '),
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') {
                          _showForm(user);
                        } else {
                          _delete(user);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('تعديل')),
                        PopupMenuItem(value: 'delete', child: Text('حذف')),
                      ],
                    ),
                    onTap: () => _showForm(user),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showForm(),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('مستخدم جديد'),
      ),
    );
  }
}
