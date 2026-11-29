import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import 'reader_screen.dart';

/// Chi tiết truyện: giới thiệu, danh sách chương, nút đọc từ đầu / đọc tiếp.
class NovelDetailScreen extends StatefulWidget {
  final Map<String, dynamic> novel;

  const NovelDetailScreen({super.key, required this.novel});

  @override
  State<NovelDetailScreen> createState() => _NovelDetailScreenState();
}

class _NovelDetailScreenState extends State<NovelDetailScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _chapters = [];
  int? _lastChapterNumber;
  bool _loading = true;
  String? _error;

  int get _novelId => widget.novel['id'] as int;
  String get _title => (widget.novel['title'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Supabase mặc định trả tối đa 1000 dòng/lần → tải theo từng trang.
      const page = 1000;
      final all = <Map<String, dynamic>>[];
      for (var from = 0;; from += page) {
        final data = await _supabase
            .from('chapters')
            .select('id, chapter_number, title')
            .eq('novel_id', _novelId)
            .order('chapter_number', ascending: true)
            .range(from, from + page - 1);
        final rows = List<Map<String, dynamic>>.from(data);
        all.addAll(rows);
        if (rows.length < page) break;
      }
      if (mounted) setState(() => _chapters = all);
      await _loadProgress();
    } catch (e) {
      if (mounted) setState(() => _error = 'Không tải được danh sách chương.\n$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadProgress() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final p = await _supabase
          .from('reading_progress')
          .select('last_chapter_number')
          .eq('user_id', uid)
          .eq('novel_id', _novelId)
          .maybeSingle();
      if (mounted) {
        setState(() => _lastChapterNumber = p?['last_chapter_number'] as int?);
      }
    } catch (_) {}
  }

  Future<void> _openReader(int index) async {
    if (_chapters.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          novelId: _novelId,
          novelTitle: _title,
          chapters: _chapters,
          initialIndex: index,
        ),
      ),
    );
    _loadProgress(); // cập nhật nút "Đọc tiếp" khi quay lại
  }

  int get _resumeIndex {
    if (_lastChapterNumber == null) return 0;
    final i = _chapters.indexWhere((c) => c['chapter_number'] == _lastChapterNumber);
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) {
    final hasProgress = _lastChapterNumber != null && _chapters.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(_title, style: const TextStyle(fontSize: 16))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppTheme.textMuted)),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Text(
                      'Tác giả: ${widget.novel['author_name'] ?? 'Ẩn Danh'}',
                      style: const TextStyle(color: AppTheme.goldAccent, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      (widget.novel['synopsis'] ?? '').toString().isEmpty
                          ? 'Chưa có giới thiệu.'
                          : widget.novel['synopsis'].toString(),
                      style: const TextStyle(height: 1.6, color: AppTheme.textPrimary),
                    ),
                    const SizedBox(height: 16),
                    if (_chapters.isEmpty)
                      const Text('Truyện chưa có chương nào.',
                          style: TextStyle(color: AppTheme.textMuted))
                    else
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.goldAccent,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: () => _openReader(hasProgress ? _resumeIndex : 0),
                              icon: const Icon(Icons.menu_book),
                              label: Text(hasProgress
                                  ? 'Đọc tiếp (chương $_lastChapterNumber)'
                                  : 'Đọc từ đầu'),
                            ),
                          ),
                          if (hasProgress) ...[
                            const SizedBox(width: 10),
                            OutlinedButton(
                              onPressed: () => _openReader(0),
                              child: const Text('Từ đầu'),
                            ),
                          ],
                        ],
                      ),
                    const SizedBox(height: 18),
                    Text(
                      'DANH SÁCH CHƯƠNG (${_chapters.length})',
                      style: const TextStyle(
                          color: AppTheme.goldAccent, fontWeight: FontWeight.bold, letterSpacing: 1),
                    ),
                    const SizedBox(height: 8),
                    ..._chapters.asMap().entries.map((e) {
                      final c = e.value;
                      final isLast = c['chapter_number'] == _lastChapterNumber;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Chương ${c['chapter_number']}: ${c['title'] ?? ''}',
                          style: TextStyle(color: isLast ? AppTheme.goldAccent : AppTheme.textPrimary),
                        ),
                        trailing: isLast
                            ? const Icon(Icons.bookmark, size: 18, color: AppTheme.goldAccent)
                            : null,
                        onTap: () => _openReader(e.key),
                      );
                    }),
                  ],
                ),
    );
  }
}
