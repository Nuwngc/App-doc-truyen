import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import '../theme/app_theme.dart';

class OfflineAudioScreen extends StatefulWidget {
  const OfflineAudioScreen({super.key});

  @override
  State<OfflineAudioScreen> createState() => _OfflineAudioScreenState();
}

class _OfflineAudioScreenState extends State<OfflineAudioScreen> {
  final AudioPlayer _player = AudioPlayer();
  List<File> _files = [];
  File? _currentFile;
  double _speed = 1.0;

  static const List<double> _speeds = [1.0, 1.25, 1.5, 1.75, 2.0];

  @override
  void initState() {
    super.initState();
    _scanLocalAudio();
  }

  Future<void> _scanLocalAudio() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${baseDir.path}/audio_downloads');
    if (!await downloadDir.exists()) {
      setState(() => _files = []);
      return;
    }

    final list = downloadDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.mp3'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    if (mounted) setState(() => _files = list);
  }

  Future<void> _playFile(File file) async {
    setState(() => _currentFile = file);
    await _player.setFilePath(file.path);
    await _player.setSpeed(_speed);
    _player.play();
  }

  Future<void> _cycleSpeed() async {
    final nextIdx = (_speeds.indexOf(_speed) + 1) % _speeds.length;
    setState(() => _speed = _speeds[nextIdx]);
    await _player.setSpeed(_speed);
  }

  Future<void> _deleteFile(File file) async {
    if (_currentFile?.path == file.path) {
      await _player.stop();
      setState(() => _currentFile = null);
    }
    if (await file.exists()) await file.delete();
    _scanLocalAudio();
  }

  String _formatDuration(Duration? d) {
    if (d == null) return '00:00';
    final hours = d.inHours;
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mins:$secs' : '$mins:$secs';
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('KHO AUDIO OFFLINE', style: TextStyle(fontSize: 16, letterSpacing: 1.2)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _scanLocalAudio),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _files.isEmpty
                ? const Center(
                    child: Text(
                      'Chưa có file audio nào trong máy.\nHãy tải gộp chương từ màn hình đọc truyện.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textMuted, height: 1.6),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _files.length,
                    itemBuilder: (_, i) {
                      final f = _files[i];
                      final name = f.path.split(Platform.pathSeparator).last.replaceAll('.mp3', '');
                      final sizeMB = (f.lengthSync() / (1024 * 1024)).toStringAsFixed(1);
                      final isSelected = _currentFile?.path == f.path;

                      return Card(
                        color: isSelected ? const Color(0xFF1D2432) : AppTheme.surfaceDark,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            isSelected ? Icons.graphic_eq : Icons.audiotrack,
                            color: isSelected ? AppTheme.goldAccent : AppTheme.textMuted,
                          ),
                          title: Text(
                            name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isSelected ? AppTheme.goldAccent : AppTheme.textPrimary,
                            ),
                          ),
                          subtitle: Text('$sizeMB MB • Nghe không cần mạng',
                              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                          onTap: () => _playFile(f),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                            onPressed: () => _deleteFile(f),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (_currentFile != null) _buildPlayerBar(),
        ],
      ),
    );
  }

  Widget _buildPlayerBar() {
    final title = _currentFile!.path.split(Platform.pathSeparator).last.replaceAll('.mp3', '');

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceDark,
        border: Border(top: BorderSide(color: AppTheme.goldAccent, width: 0.7)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.goldAccent),
          ),
          StreamBuilder<Duration>(
            stream: _player.positionStream,
            builder: (_, snap) {
              final pos = snap.data ?? Duration.zero;
              final dur = _player.duration ?? Duration.zero;
              final maxVal = dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1.0;

              return Column(
                children: [
                  Slider(
                    activeColor: AppTheme.goldAccent,
                    inactiveColor: AppTheme.cardBorder,
                    min: 0,
                    max: maxVal,
                    value: pos.inMilliseconds.toDouble().clamp(0, maxVal),
                    onChanged: (v) => _player.seek(Duration(milliseconds: v.toInt())),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_formatDuration(pos), style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                      Text(_formatDuration(dur), style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              TextButton(
                onPressed: _cycleSpeed,
                child: Text('${_speed}x', style: const TextStyle(color: AppTheme.goldAccent)),
              ),
              IconButton(
                icon: const Icon(Icons.replay_10),
                onPressed: () => _player.seek(_player.position - const Duration(seconds: 15)),
              ),
              StreamBuilder<bool>(
                stream: _player.playingStream,
                builder: (_, snap) {
                  final playing = snap.data ?? false;
                  return CircleAvatar(
                    radius: 24,
                    backgroundColor: AppTheme.goldAccent,
                    child: IconButton(
                      icon: Icon(playing ? Icons.pause : Icons.play_arrow, color: Colors.black),
                      onPressed: () => playing ? _player.pause() : _player.play(),
                    ),
                  );
                },
              ),
              IconButton(
                icon: const Icon(Icons.forward_10),
                onPressed: () => _player.seek(_player.position + const Duration(seconds: 15)),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: AppTheme.textMuted),
                onPressed: () {
                  _player.stop();
                  setState(() => _currentFile = null);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
