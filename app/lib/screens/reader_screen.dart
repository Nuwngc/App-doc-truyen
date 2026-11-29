import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../widgets/merge_download_sheet.dart';

/// Màn đọc truyện. `chapters` chỉ chứa metadata (id, chapter_number, title);
/// nội dung từng chương được tải theo yêu cầu và cache trong phiên đọc.
class ReaderScreen extends StatefulWidget {
  final int novelId;
  final String novelTitle;
  final List<Map<String, dynamic>> chapters;
  final int initialIndex;

  const ReaderScreen({
    super.key,
    required this.novelId,
    required this.novelTitle,
    required this.chapters,
    this.initialIndex = 0,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final _supabase = Supabase.instance.client;
  final _scrollCtrl = ScrollController();
  final Map<int, String> _contentCache = {};
  final Set<int> _rewarded = {}; // chương đã nhận EXP trong phiên này

  late int _currentIndex;
  double _fontSize = 18;
  bool _loadingContent = true;
  String? _error;

  static const String _audioApiUrl = String.fromEnvironment(
    'AUDIO_API_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  int _chapterId(int index) => widget.chapters[index]['id'] as int;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.chapters.length - 1);
    _rewarded.add(_currentIndex);
    _showChapter(_currentIndex);
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<String> _fetchContent(int index) async {
    final id = _chapterId(index);
    final cached = _contentCache[id];
    if (cached != null) return cached;
    final row = await _supabase.from('chapters').select('content').eq('id', id).single();
    final text = (row['content'] ?? '').toString();
    _contentCache[id] = text;
    return text;
  }

  Future<void> _showChapter(int index) async {
    setState(() {
      _currentIndex = index;
      _loadingContent = !_contentCache.containsKey(_chapterId(index));
      _error = null;
    });
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);

    try {
      await _fetchContent(index);
      if (!mounted || index != _currentIndex) return;
      setState(() => _loadingContent = false);
      _saveProgress(index);
      // Tải trước chương kế tiếp cho mượt.
      if (index + 1 < widget.chapters.length) {
        _fetchContent(index + 1).catchError((_) => '');
      }
    } catch (e) {
      if (mounted && index == _currentIndex) {
        setState(() {
          _loadingContent = false;
          _error = 'Không tải được nội dung chương.\n$e';
        });
      }
    }
  }

  Future<void> _saveProgress(int index) async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;
    try {
      await _supabase.from('reading_progress').upsert({
        'user_id': uid,
        'novel_id': widget.novelId,
        'last_chapter_number': widget.chapters[index]['chapter_number'],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {}
  }

  Future<void> _goChapter(int nextIndex) async {
    if (nextIndex < 0 || nextIndex >= widget.chapters.length) return;
    final isForward = nextIndex > _currentIndex;
    await _showChapter(nextIndex);

    // Chỉ cộng EXP khi sang chương mới chưa đọc trong phiên (chống bấm qua lại lấy EXP).
    if (isForward && _rewarded.add(nextIndex)) {
      try {
        await _supabase.rpc('add_cultivation_exp', params: {'points': 10});
      } catch (_) {}
    }
  }

  void _openMergeSheet() {
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MergeDownloadSheet(
        apiBaseUrl: _audioApiUrl,
        novelTitle: widget.novelTitle,
        chapters: widget.chapters,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chapter = widget.chapters[_currentIndex];
    final chNum = chapter['chapter_number'];
    final chTitle = chapter['title'] ?? '';
    final content = _contentCache[_chapterId(_currentIndex)] ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text('Chương $chNum', style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            tooltip: 'Giảm cỡ chữ',
            icon: const Icon(Icons.text_decrease),
            onPressed: () => setState(() => _fontSize = (_fontSize - 1).clamp(14, 28)),
          ),
          IconButton(
            tooltip: 'Tăng cỡ chữ',
            icon: const Icon(Icons.text_increase),
            onPressed: () => setState(() => _fontSize = (_fontSize + 1).clamp(14, 28)),
          ),
          IconButton(
            tooltip: 'Tải gộp MP3',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: _openMergeSheet,
          ),
        ],
      ),
      body: SingleChildScrollView(
        controller: _scrollCtrl,
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chương $chNum: $chTitle',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.goldAccent,
              ),
            ),
            const SizedBox(height: 18),
            if (_loadingContent)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Column(
                children: [
                  Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.textMuted)),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => _showChapter(_currentIndex),
                    child: const Text('Thử lại'),
                  ),
                ],
              )
            else
              Text(
                content,
                style: TextStyle(
                  fontSize: _fontSize,
                  height: 1.75,
                  color: AppTheme.textPrimary,
                ),
              ),
            const SizedBox(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  onPressed: _currentIndex > 0 ? () => _goChapter(_currentIndex - 1) : null,
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Chương trước'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.goldAccent,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: _currentIndex < widget.chapters.length - 1
                      ? () => _goChapter(_currentIndex + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('Chương sau (+10 EXP)'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
