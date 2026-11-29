import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../theme/app_theme.dart';

class MergeDownloadSheet extends StatefulWidget {
  final String apiBaseUrl;
  final String novelTitle;
  /// Danh sách chương dạng [{'id': 1, 'chapter_number': 1, 'title': '...'}, ...]
  final List<Map<String, dynamic>> chapters;

  const MergeDownloadSheet({
    super.key,
    required this.apiBaseUrl,
    required this.novelTitle,
    required this.chapters,
  });

  @override
  State<MergeDownloadSheet> createState() => _MergeDownloadSheetState();
}

class _MergeDownloadSheetState extends State<MergeDownloadSheet> {
  int _startIndex = 0;
  int _endIndex = 0;
  bool _isDownloading = false;
  double _downloadedMB = 0;
  double? _progress;
  CancelToken? _cancelToken;

  @override
  void initState() {
    super.initState();
    if (widget.chapters.isNotEmpty) {
      _endIndex = (widget.chapters.length - 1).clamp(0, 9); // Mặc định gợi ý gộp 10 chương
    }
  }

  int get _selectedCount => (_endIndex - _startIndex) + 1;

  Future<void> _startDownload() async {
    if (_selectedCount <= 0 || _selectedCount > 50) return;

    setState(() {
      _isDownloading = true;
      _downloadedMB = 0;
      _progress = null;
      _cancelToken = CancelToken();
    });

    try {
      final selected = widget.chapters.sublist(_startIndex, _endIndex + 1);
      final chapterIds = selected.map<int>((c) => c['id'] as int).toList();
      final fromNum = selected.first['chapter_number'];
      final toNum = selected.last['chapter_number'];

      final baseDir = await getApplicationDocumentsDirectory();
      final downloadDir = Directory('${baseDir.path}/audio_downloads');
      if (!await downloadDir.exists()) {
        await downloadDir.create(recursive: true);
      }

      final safeTitle = widget.novelTitle.replaceAll(RegExp(r'[^\w\s\-À-ỹ]'), '').trim();
      final fileName = '${safeTitle}_C$fromNum-C$toNum.mp3';
      final savePath = '${downloadDir.path}/$fileName';

      await Dio().download(
        '${widget.apiBaseUrl}/api/audio/merge',
        savePath,
        cancelToken: _cancelToken,
        data: {
          'novel_title': widget.novelTitle,
          'chapter_ids': chapterIds,
        },
        options: Options(
          method: 'POST',
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(minutes: 5),
        ),
        onReceiveProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _downloadedMB = received / (1024 * 1024);
            _progress = total > 0 ? received / total : null;
          });
        },
      );

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã tải xong: $fileName'),
            backgroundColor: AppTheme.surfaceDark,
          ),
        );
      }
    } on DioException catch (e) {
      if (mounted && !CancelToken.isCancel(e)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tải thất bại: ${e.message}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tải thất bại: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxIdx = widget.chapters.length - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'TẢI GỘP AUDIO (SERVER RUST)',
                style: TextStyle(
                  color: AppTheme.goldAccent,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
              Text(
                '$_selectedCount / 50 chương',
                style: TextStyle(
                  color: _selectedCount > 50 ? Colors.redAccent : AppTheme.jadeAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: _startIndex,
                  dropdownColor: AppTheme.bgDark,
                  decoration: const InputDecoration(labelText: 'Từ chương'),
                  items: List.generate(
                    widget.chapters.length,
                    (i) => DropdownMenuItem(
                      value: i,
                      child: Text('Chương ${widget.chapters[i]['chapter_number']}'),
                    ),
                  ),
                  onChanged: _isDownloading
                      ? null
                      : (val) => setState(() {
                            _startIndex = val!;
                            if (_endIndex < _startIndex) _endIndex = _startIndex;
                            if (_endIndex - _startIndex >= 50) {
                              _endIndex = (_startIndex + 49).clamp(0, maxIdx);
                            }
                          }),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: _endIndex,
                  dropdownColor: AppTheme.bgDark,
                  decoration: const InputDecoration(labelText: 'Đến chương'),
                  items: List.generate(
                    widget.chapters.length,
                    (i) => DropdownMenuItem(
                      value: i,
                      enabled: i >= _startIndex && (i - _startIndex) < 50,
                      child: Text('Chương ${widget.chapters[i]['chapter_number']}'),
                    ),
                  ),
                  onChanged: _isDownloading ? null : (val) => setState(() => _endIndex = val!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_isDownloading) ...[
            LinearProgressIndicator(
              value: _progress,
              backgroundColor: AppTheme.bgDark,
              color: AppTheme.goldAccent,
            ),
            const SizedBox(height: 8),
            Text(
              'Server đang tổng hợp & truyền tải... (${_downloadedMB.toStringAsFixed(2)} MB)',
              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 14),
          ],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isDownloading ? Colors.redAccent : AppTheme.goldAccent,
                foregroundColor: _isDownloading ? Colors.white : Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _isDownloading
                  ? () => _cancelToken?.cancel()
                  : (_selectedCount > 0 && _selectedCount <= 50 ? _startDownload : null),
              icon: Icon(_isDownloading ? Icons.stop : Icons.merge_type),
              label: Text(
                _isDownloading
                    ? 'Hủy tải xuống'
                    : 'Gộp & Tải $_selectedCount chương (.MP3)',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
