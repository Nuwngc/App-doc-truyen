import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../services/api_service.dart';

class ReaderScreen extends StatefulWidget {
  final List<Map<String, dynamic>> chapters;
  final int initialIndex;

  const ReaderScreen({
    super.key,
    required this.chapters,
    required this.initialIndex,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  Timer? _cultivationTimer;

  late int _currentIndex;
  bool _isPlayingAudio = false;
  bool _loadingAudio = false;
  double _fontSize = 18;
  bool _darkMode = false;
  String _cultivationStatus = 'Đang tụ linh khí (mỗi 60s đọc/nghe online nhận EXP)...';

  Map<String, dynamic> get _currentChapter => widget.chapters[_currentIndex];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _startCultivationTimer();

    _audioPlayer.playerStateStream.listen((state) {
      if (!mounted) return;
      if (state.processingState == ProcessingState.completed) {
        setState(() => _isPlayingAudio = false);
        // Tự động chuyển chương tiếp theo khi nghe hết
        if (_currentIndex < widget.chapters.length - 1) {
          _changeChapter(_currentIndex + 1, autoPlayAudio: true);
        }
      }
    });
  }

  void _startCultivationTimer() {
    _cultivationTimer?.cancel();
    _cultivationTimer = Timer.periodic(const Duration(seconds: 60), (_) async {
      final mode = _isPlayingAudio ? 'audio' : 'text';
      try {
        final result = await ApiService.claimCultivationExp(
          chapterId: _currentChapter['id'] as int,
          mode: mode,
        );
        if (result != null && result['status'] == 'success' && mounted) {
          setState(() {
            _cultivationStatus =
                '+${result['gained']} EXP (${mode == 'audio' ? 'Nghe' : 'Đọc'}) • ${result['realm']} (${result['total_exp']} EXP)';
          });
        }
      } catch (_) {}
    });
  }

  Future<void> _toggleAudio() async {
    if (_isPlayingAudio) {
      await _audioPlayer.pause();
      setState(() => _isPlayingAudio = false);
      return;
    }

    setState(() => _loadingAudio = true);
    try {
      final url = ApiService.getChapterAudioUrl(_currentChapter['id'] as int);
      await _audioPlayer.setUrl(url);
      _audioPlayer.play();
      if (mounted) setState(() => _isPlayingAudio = true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không phát được audio từ server: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingAudio = false);
    }
  }

  Future<void> _changeChapter(int newIndex, {bool autoPlayAudio = false}) async {
    await _audioPlayer.stop();
    setState(() {
      _currentIndex = newIndex;
      _isPlayingAudio = false;
    });
    if (autoPlayAudio) {
      await _toggleAudio();
    }
  }

  @override
  void dispose() {
    _cultivationTimer?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _darkMode ? const Color(0xFF1A1A1E) : const Color(0xFFFDFBF7);
    final textColor = _darkMode ? Colors.grey.shade200 : Colors.black87;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: Text(
          'C.${_currentChapter['chapter_number']}: ${_currentChapter['title']}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.text_decrease),
            onPressed: () => setState(() => _fontSize = (_fontSize - 2).clamp(14, 30)),
          ),
          IconButton(
            icon: const Icon(Icons.text_increase),
            onPressed: () => setState(() => _fontSize = (_fontSize + 2).clamp(14, 30)),
          ),
          IconButton(
            icon: Icon(_darkMode ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => setState(() => _darkMode = !_darkMode),
          ),
          _loadingAudio
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  icon: Icon(_isPlayingAudio ? Icons.pause_circle : Icons.headphones),
                  tooltip: 'Nghe giọng Google từ Server',
                  onPressed: _toggleAudio,
                ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.amber.shade100,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              _cultivationStatus,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Text(
                (_currentChapter['content'] ?? '').toString(),
                style: TextStyle(
                  fontSize: _fontSize,
                  height: 1.75,
                  color: textColor,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Chương trước'),
                    onPressed: _currentIndex > 0
                        ? () => _changeChapter(_currentIndex - 1)
                        : null,
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Chương sau'),
                    onPressed: _currentIndex < widget.chapters.length - 1
                        ? () => _changeChapter(_currentIndex + 1)
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
