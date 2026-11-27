import 'package:flutter/material.dart';
import '../services/api_service.dart';

class QtvScreen extends StatefulWidget {
  const QtvScreen({super.key});

  @override
  State<QtvScreen> createState() => _QtvScreenState();
}

class _QtvScreenState extends State<QtvScreen> {
  List<Map<String, dynamic>> _pendingStories = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    setState(() => _loading = true);
    try {
      final res = await ApiService.supabase
          .from('stories')
          .select('id, title, description, status, profiles(username)')
          .eq('status', 'pending')
          .order('created_at', ascending: true);
      if (mounted) {
        setState(() => _pendingStories = List<Map<String, dynamic>>.from(res));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updateStatus(int storyId, String status) async {
    await ApiService.supabase
        .from('stories')
        .update({'status': status})
        .eq('id', storyId);
    _loadPending();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Khu Vực QTV (Duyệt Truyện)')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _pendingStories.isEmpty
              ? const Center(child: Text('Không có truyện nào đang chờ duyệt.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _pendingStories.length,
                  itemBuilder: (context, index) {
                    final s = _pendingStories[index];
                    final author = (s['profiles'] as Map<String, dynamic>?)?['username'] ?? '';
                    return Card(
                      child: ListTile(
                        title: Text(s['title'] ?? ''),
                        subtitle: Text('Tác giả: $author\n${s['description'] ?? ''}'),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.check_circle, color: Colors.green),
                              tooltip: 'Duyệt',
                              onPressed: () => _updateStatus(s['id'] as int, 'approved'),
                            ),
                            IconButton(
                              icon: const Icon(Icons.cancel, color: Colors.red),
                              tooltip: 'Từ chối',
                              onPressed: () => _updateStatus(s['id'] as int, 'rejected'),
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
