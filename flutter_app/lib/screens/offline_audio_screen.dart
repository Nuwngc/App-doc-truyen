import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../services/api_service.dart';

class OfflineAudioScreen extends StatefulWidget {
  const OfflineAudioScreen({super.key});

  @override
  State<OfflineAudioScreen> createState() => _OfflineAudioScreenState();
}

class _OfflineAudioScreenState extends State<OfflineAudioScreen> {
  final AudioPlayer _player = AudioPlayer();
  List<File> _files = [];
  String? _playingPath;

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    final files = await ApiService.listOfflineAudioFiles();
    if (mounted) setState(() => _files = files);
  }

  Future<void> _playOrPause(File file) async {
    if (_playingPath == file.path && _player.playing) {
      await _player.pause();
      setState(() {});
      return;
    }
    await _player.setFilePath(file.path);
    _player.play();
    setState(() => _playingPath = file.path);
  }

  Future<void> _deleteFile(File file) async {
    if (_playingPath == file.path) {
      await _player.stop();
      _playingPath = null;
    }
    await file.delete();
    await _loadFiles();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audio Đã Tải (Offline)')),
      body: _files.isEmpty
          ? const Center(child: Text('Chưa có file audio nào được tải về.'))
          : ListView.separated(
              itemCount: _files.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final file = _files[index];
                final name = file.path.split(Platform.pathSeparator).last;
                final sizeMb = (file.lengthSync() / (1024 * 1024)).toStringAsFixed(2);
                final isPlaying = _playingPath == file.path && _player.playing;

                return ListTile(
                  leading: IconButton(
                    icon: Icon(isPlaying ? Icons.pause_circle : Icons.play_circle),
                    iconSize: 34,
                    onPressed: () => _playOrPause(file),
                  ),
                  title: Text(name),
                  subtitle: Text('$sizeMb MB'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _deleteFile(file),
                  ),
                );
              },
            ),
    );
  }
}
