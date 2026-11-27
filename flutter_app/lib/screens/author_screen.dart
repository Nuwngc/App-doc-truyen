import 'package:flutter/material.dart';
import '../services/api_service.dart';

class AuthorScreen extends StatefulWidget {
  const AuthorScreen({super.key});

  @override
  State<AuthorScreen> createState() => _AuthorScreenState();
}

class _AuthorScreenState extends State<AuthorScreen> {
  List<Map<String, dynamic>> _myStories = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadMyStories();
  }

  Future<void> _loadMyStories() async {
    setState(() => _loading = true);
    try {
      final uid = ApiService.supabase.auth.currentUser!.id;
      final res = await ApiService.supabase
          .from('stories')
          .select('id, title, description, status, chapters(id, chapter_number, title, views, author_exp_earned)')
          .eq('author_id', uid)
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() => _myStories = List<Map<String, dynamic>>.from(res));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCreateStoryDialog() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tạo truyện mới'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Tên truyện'),
            ),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Giới thiệu ngắn'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              final uid = ApiService.supabase.auth.currentUser!.id;
              await ApiService.supabase.from('stories').insert({
                'title': titleCtrl.text.trim(),
                'description': descCtrl.text.trim(),
                'author_id': uid,
                'status': 'pending',
              });
              if (ctx.mounted) Navigator.pop(ctx);
              _loadMyStories();
            },
            child: const Text('Gửi duyệt'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddChapterDialog(int storyId, int nextChapterNum) async {
    final numCtrl = TextEditingController(text: nextChapterNum.toString());
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng chương mới'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: numCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Số chương'),
              ),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Tiêu đề chương'),
              ),
              TextField(
                controller: contentCtrl,
                maxLines: 8,
                decoration: const InputDecoration(labelText: 'Nội dung chương'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () async {
              final numVal = int.tryParse(numCtrl.text.trim()) ?? nextChapterNum;
              if (titleCtrl.text.trim().isEmpty || contentCtrl.text.trim().isEmpty) return;
              await ApiService.supabase.from('chapters').insert({
                'story_id': storyId,
                'chapter_number': numVal,
                'title': titleCtrl.text.trim(),
                'content': contentCtrl.text.trim(),
              });
              if (ctx.mounted) Navigator.pop(ctx);
              _loadMyStories();
            },
            child: const Text('Đăng chương'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Khu Vực Tác Giả')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Tạo truyện'),
        onPressed: _showCreateStoryDialog,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _myStories.isEmpty
              ? const Center(child: Text('Bạn chưa sáng tác truyện nào.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _myStories.length,
                  itemBuilder: (context, index) {
                    final story = _myStories[index];
                    final chapters = List<Map<String, dynamic>>.from(story['chapters'] ?? []);
                    final totalExpFromStory = chapters.fold<int>(
                      0,
                      (sum, ch) => sum + ((ch['author_exp_earned'] ?? 0) as int),
                    );

                    return Card(
                      child: ExpansionTile(
                        title: Text(story['title'] ?? ''),
                        subtitle: Text(
                          'Trạng thái: ${story['status']} • ${chapters.length} chương • Tu vi thu được: +$totalExpFromStory EXP',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.post_add),
                          tooltip: 'Thêm chương',
                          onPressed: () => _showAddChapterDialog(
                            story['id'] as int,
                            chapters.length + 1,
                          ),
                        ),
                        children: chapters.map((ch) {
                          return ListTile(
                            dense: true,
                            title: Text('Chương ${ch['chapter_number']}: ${ch['title']}'),
                            subtitle: Text(
                              'Lượt đọc: ${ch['views']} • Tu vi chương mang lại: +${ch['author_exp_earned']} EXP',
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
    );
  }
}
