import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import 'novel_detail_screen.dart';

/// Thư viện: danh sách truyện đã duyệt (status = approved) + tìm kiếm.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _supabase = Supabase.instance.client;
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _novels = [];
  String _query = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _supabase
          .from('novels')
          .select('id, title, author_name, synopsis, cover_url, created_at')
          .eq('status', 'approved')
          .order('created_at', ascending: false)
          .limit(200);
      if (mounted) setState(() => _novels = List<Map<String, dynamic>>.from(data));
    } catch (e) {
      if (mounted) setState(() => _error = 'Không tải được danh sách truyện.\n$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _novels;
    return _novels.where((n) {
      final title = (n['title'] ?? '').toString().toLowerCase();
      final author = (n['author_name'] ?? '').toString().toLowerCase();
      return title.contains(q) || author.contains(q);
    }).toList();
  }

  Widget _cover(String? url) {
    const size = 56.0;
    final placeholder = Container(
      width: size,
      height: size * 1.4,
      color: AppTheme.bgDark,
      child: const Icon(Icons.auto_stories, color: AppTheme.goldAccent),
    );
    if (url == null || url.isEmpty) return placeholder;
    return Image.network(
      url,
      width: size,
      height: size * 1.4,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => placeholder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: const Text('TÀNG KINH CÁC', style: TextStyle(fontSize: 16)),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Tìm theo tên truyện hoặc tác giả...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppTheme.textMuted)),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: items.isEmpty
                            ? ListView(children: const [
                                SizedBox(height: 120),
                                Center(
                                  child: Text('Chưa có truyện nào.',
                                      style: TextStyle(color: AppTheme.textMuted)),
                                ),
                              ])
                            : ListView.builder(
                                padding: const EdgeInsets.all(12),
                                itemCount: items.length,
                                itemBuilder: (_, i) {
                                  final n = items[i];
                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => NovelDetailScreen(novel: n),
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(10),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(6),
                                              child: _cover(n['cover_url'] as String?),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    n['title'] ?? '',
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                        fontWeight: FontWeight.bold, fontSize: 15),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'Tác giả: ${n['author_name'] ?? 'Ẩn Danh'}',
                                                    style: const TextStyle(
                                                        fontSize: 12, color: AppTheme.goldAccent),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    (n['synopsis'] ?? '').toString(),
                                                    maxLines: 3,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                        fontSize: 12.5,
                                                        height: 1.4,
                                                        color: AppTheme.textMuted),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}
