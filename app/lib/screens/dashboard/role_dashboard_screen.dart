import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/app_theme.dart';

class RoleDashboardScreen extends StatefulWidget {
  final String userRole;

  const RoleDashboardScreen({super.key, required this.userRole});

  @override
  State<RoleDashboardScreen> createState() => _RoleDashboardScreenState();
}

class _RoleDashboardScreenState extends State<RoleDashboardScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _pendingNovels = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() => _loading = true);
    try {
      final data = await _supabase
          .from('novels')
          .select('id, title, author_name, status, created_at')
          .order('created_at', ascending: false)
          .limit(30);
      if (mounted) {
        setState(() => _pendingNovels = List<Map<String, dynamic>>.from(data));
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updateStatus(int novelId, String status) async {
    await _supabase.from('novels').update({'status': status}).eq('id', novelId);
    _loadDashboard();
  }

  @override
  Widget build(BuildContext context) {
    final canApprove = widget.userRole == 'admin' || widget.userRole == 'qtv';

    return Scaffold(
      appBar: AppBar(
        title: Text('TỔNG ĐÀN (${widget.userRole.toUpperCase()})',
            style: const TextStyle(fontSize: 16, letterSpacing: 1.1)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadDashboard),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _pendingNovels.isEmpty
              ? const Center(
                  child: Text('Chưa có truyện nào cần xử lý.',
                      style: TextStyle(color: AppTheme.textMuted)),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _pendingNovels.length,
                  itemBuilder: (_, i) {
                    final n = _pendingNovels[i];
                    final status = n['status'] ?? 'pending';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(n['title'] ?? '',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          'Tác giả: ${n['author_name']} • Trạng thái: $status',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                        trailing: canApprove && status == 'pending'
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.check_circle, color: AppTheme.jadeAccent),
                                    onPressed: () => _updateStatus(n['id'] as int, 'approved'),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.cancel, color: Colors.redAccent),
                                    onPressed: () => _updateStatus(n['id'] as int, 'rejected'),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    );
                  },
                ),
    );
  }
}
