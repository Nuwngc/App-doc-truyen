import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ApiService {
  static const String audioServerUrl = String.fromEnvironment(
    'AUDIO_SERVER_URL',
    defaultValue: 'https://your-audio-server.onrender.com',
  );

  static final SupabaseClient supabase = Supabase.instance.client;
  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(minutes: 10),
    ),
  );

  /// URL phát trực tuyến giọng đọc Google từ server
  static String getChapterAudioUrl(int chapterId) {
    return '$audioServerUrl/api/audio/chapter/$chapterId';
  }

  /// Lấy hồ sơ cá nhân (quyền hạn, cảnh giới, EXP)
  static Future<Map<String, dynamic>?> getMyProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) return null;
    final res = await supabase
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();
    return res;
  }

  /// Gọi RPC cộng Tu Vi (độc giả + tác giả theo người đọc)
  static Future<Map<String, dynamic>?> claimCultivationExp({
    required int chapterId,
    required String mode, // 'text' hoặc 'audio'
  }) async {
    final res = await supabase.rpc('claim_cultivation_exp', params: {
      'p_chapter_id': chapterId,
      'p_mode': mode,
    });
    if (res is Map<String, dynamic>) return res;
    return null;
  }

  /// Thư mục lưu audio offline trong máy
  static Future<Directory> getOfflineAudioDir() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final audioDir = Directory('${baseDir.path}/offline_audio');
    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }
    return audioDir;
  }

  /// Danh sách file audio đã tải về máy
  static Future<List<File>> listOfflineAudioFiles() async {
    final dir = await getOfflineAudioDir();
    final entities = dir.listSync();
    final files = entities
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.mp3'))
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  /// Tải lẻ 1 chương audio
  static Future<String> downloadSingleChapterAudio({
    required int chapterId,
    required String fileName,
    void Function(int received, int total)? onProgress,
  }) async {
    final dir = await getOfflineAudioDir();
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final savePath = '${dir.path}/$safeName.mp3';

    final response = await _dio.get<List<int>>(
      '$audioServerUrl/api/audio/chapter/$chapterId?download=true',
      options: Options(responseType: ResponseType.bytes),
      onReceiveProgress: onProgress,
    );

    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) {
      throw Exception('Không nhận được dữ liệu audio từ server.');
    }
    final file = File(savePath);
    await file.writeAsBytes(bytes, flush: true);
    return savePath;
  }

  /// Gộp nhiều chương thành 1 file MP3 duy nhất và tải về máy
  static Future<String> downloadMergedAudio({
    required List<int> chapterIds,
    required String fileName,
    void Function(int received, int total)? onProgress,
  }) async {
    final dir = await getOfflineAudioDir();
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final savePath = '${dir.path}/$safeName.mp3';

    final response = await _dio.post<List<int>>(
      '$audioServerUrl/api/audio/merge',
      data: {'chapter_ids': chapterIds},
      options: Options(
        responseType: ResponseType.bytes,
        headers: {'Content-Type': 'application/json'},
      ),
      onReceiveProgress: onProgress,
    );

    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) {
      throw Exception('Không thể gộp audio từ server.');
    }
    final file = File(savePath);
    await file.writeAsBytes(bytes, flush: true);
    return savePath;
  }
}
