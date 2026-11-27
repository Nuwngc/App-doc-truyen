import 'package:flutter/material.dart';
import '../services/api_service.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  List<Map<String, dynamic>> _users = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => _loading = true);
    try {
      final res = await ApiService.supabase
          .from('profiles')
          .select('id, username, role, exp, realm, is_banned')
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() => _users = List<Map<String, dynamic>>.from(res));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeRole(String userId, String newRole) async {
    await ApiService.supabase
        .from('profiles')
        .update({'role': newRole})
        .eq('id', userId);
    _loadUsers();
  }

  Future<void> _toggleBan(String userId, bool currentBanned) async {
    await ApiService.supabase
        .from('profiles')
        .update({'is_banned': !currentBanned})
        .eq('id', userId);
    _loadUsers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Khu Vực Admin (Phân Quyền)')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _users.length,
              itemBuilder: (context, index) {
                final u = _users[index];
                final role = (u['role'] ?? 'user').toString();
                final isBanned = (u['is_banned'] ?? false) as bool;

                return Card(
                  child: ListTile(
                    title: Text('${u['username']} (${u['realm']})'),
                    subtitle: Text('EXP: ${u['exp']} • ${isBanned ? 'ĐÃ KHÓA' : 'Hoạt động'}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButton<String>(
                          value: role,
                          items: const [
                            DropdownMenuItem(value: 'user', child: Text('User')),
                            DropdownMenuItem(value: 'author', child: Text('Tác giả')),
                            DropdownMenuItem(value: 'qtv', child: Text('QTV')),
                            DropdownMenuItem(value: 'admin', child: Text('Admin')),
                          ],
                          onChanged: (val) {
                            if (val != null) _changeRole(u['id'] as String, val);
                          },
                        ),
                        IconButton(
                          icon: Icon(
                            isBanned ? Icons.lock_open : Icons.block,
                            color: isBanned ? Colors.green : Colors.red,
                          ),
                          tooltip: isBanned ? 'Mở khóa' : 'Khóa tài khoản',
                          onPressed: () => _toggleBan(u['id'] as String, isBanned),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
