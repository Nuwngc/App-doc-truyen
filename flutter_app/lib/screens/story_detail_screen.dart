import 'package:flutter/material.dart';
import '../services/api_service.dart';
import 'reader_screen.dart';

class StoryDetailScreen extends StatefulWidget {
  final int storyId;
  final String storyTitle;

  const StoryDetailScreen({
    super.key,
    required this.storyId,
    required this.storyTitle,
  });

  @override
  State<StoryDetailScreen> createState() => _StoryDetailScreenState();
}

class _StoryDetailScreenState extends State<StoryDetailScreen> {
  List<Map<String, dynamic>> _chapters = [];
  final Set<int> _selectedChapterIds = {};
  bool _loading = true;
  bool _downloading = false;
  double _downloadProgress = 0;

  @override
  void initState() {
    super.initState();
    _loadChapters();
  }

  Future<void> _loadChapters() async {
    setState(() => _loading = true);
    try {
      final res = await ApiService.supabase
          .from('chapters')
          .select('id, chapter_number, title, content, views, author_exp_earned')
          .eq('story_id', widget.storyId)
          .order('chapter_number', ascending: true);
      if (!mounted) return;
      setState(() {
        _chapters = List<Map<String, dynamic>>.from(res);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi tải danh sách chương: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _downloadSingle(Map<String, dynamic> ch) async {
    setState(() {
      _downloading = true;
      _downloadProgress = 0;
    });
    try {
      final path = await ApiService.downloadSingleChapterAudio(
        chapterId: ch['id'] as int,
        fileName: '${widget.storyTitle}_C${ch['chapter_number']}',
        onProgress: (r, t) {
          if (t > 0 && mounted) setState(() => _downloadProgress = r / t);
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã tải audio chương ${ch['chapter_number']}: $path')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tải thất bại: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _downloadMerged() async {
    if (_selectedChapterIds.isEmpty) return;

    // Sắp xếp đúng thứ tự chapter_number
    final orderedIds = _chapters
        .where((ch) => _selectedChapterIds.contains(ch['id'] as int))
        .map((ch) => ch['id'] as int)
        .toList();

    setState(() {
      _downloading = true;
      _downloadProgress = 0;
    });
    try {
      final path = await ApiService.downloadMergedAudio(
        chapterIds: orderedIds,
        fileName: '${widget.storyTitle}_gop_${orderedIds.length}_chuong',
        onProgress: (r, t) {
          if (t > 0 && mounted) setState(() => _downloadProgress = r / t);
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã gộp & tải xong (${orderedIds.length} chương): $path')),
        );
        setState(() => _selectedChapterIds.clear());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi gộp audio: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.storyTitle),
        actions: [
          if (_chapters.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() {
                  if (_selectedChapterIds.length == _chapters.length) {
                    _selectedChapterIds.clear();
                  } else {
                    _selectedChapterIds.addAll(_chapters.map((e) => e['id'] as int));
                  }
                });
              },
              child: Text(
                _selectedChapterIds.length == _chapters.length ? 'Bỏ chọn' : 'Chọn tất cả',
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_downloading)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  const Text('Server Google đang tạo / gộp file audio MP3...'),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: _downloadProgress > 0 ? _downloadProgress : null,
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _chapters.isEmpty
                    ? const Center(child: Text('Truyện chưa có chương nào.'))
                    : ListView.separated(
                        itemCount: _chapters.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final ch = _chapters[index];
                          final id = ch['id'] as int;
                          final isSelected = _selectedChapterIds.contains(id);

                          return ListTile(
                            leading: Checkbox(
                              value: isSelected,
                              onChanged: (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedChapterIds.add(id);
                                  } else {
                                    _selectedChapterIds.remove(id);
                                  }
                                });
                              },
                            ),
                            title: Text('Chương ${ch['chapter_number']}: ${ch['title']}'),
                            subtitle: Text('Lượt đọc: ${ch['views']}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.download),
                              tooltip: 'Tải lẻ chương này',
                              onPressed: _downloading ? null : () => _downloadSingle(ch),
                            ),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReaderScreen(
                                    chapters: _chapters,
                                    initialIndex: index,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
      bottomNavigationBar: _selectedChapterIds.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.merge_type),
                  label: Text('Gộp & Tải ${_selectedChapterIds.length} chương thành 1 file MP3'),
                  onPressed: _downloading ? null : _downloadMerged,
                ),
              ),
            )
          : null,
    );
  }
}
