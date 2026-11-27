import 'package:flutter/material.dart';
import '../models/cultivation.dart';
import '../services/api_service.dart';
import 'admin_screen.dart';
import 'auth_screen.dart';
import 'author_screen.dart';
import 'offline_audio_screen.dart';
import 'qtv_screen.dart';
import 'story_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _stories = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final profile = await ApiService.getMyProfile();
      final storiesRes = await ApiService.supabase
          .from('stories')
          .select('id, title, description, status, created_at, profiles(username, realm)')
          .eq('status', 'approved')
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        _profile = profile;
        _stories = List<Map<String, dynamic>>.from(storiesRes);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi tải dữ liệu: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signOut() async {
    await ApiService.supabase.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = (_profile?['role'] ?? 'user').toString();
    final exp = (_profile?['exp'] ?? 0) as int;
    final realm = (_profile?['realm'] ?? 'Phàm Nhân').toString();
    final nextExp = CultivationHelper.nextRealmExp(exp);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tàng Kinh Các'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_done),
            tooltip: 'Audio đã tải offline',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OfflineAudioScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Đăng xuất',
            onPressed: _signOut,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Thẻ Tu Luyện cá nhân
                  Card(
                    color: Colors.indigo.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _profile?['username'] ?? 'Đạo hữu',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Chip(
                                label: Text(CultivationHelper.roleLabel(role)),
                                backgroundColor: Colors.indigo.shade100,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Cảnh giới: $realm  •  Tu vi: $exp EXP',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: CultivationHelper.progressToNextRealm(exp),
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            nextExp != null
                                ? 'Cần thêm ${nextExp - exp} EXP để đột phá cảnh giới kế tiếp'
                                : 'Đã đạt cảnh giới tối cao!',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Thanh công cụ phân quyền
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (['author', 'qtv', 'admin'].contains(role))
                        ElevatedButton.icon(
                          icon: const Icon(Icons.edit_note),
                          label: const Text('Khu Tác Giả'),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AuthorScreen()),
                            );
                            _loadData();
                          },
                        ),
                      if (['qtv', 'admin'].contains(role))
                        ElevatedButton.icon(
                          icon: const Icon(Icons.verified_user),
                          label: const Text('Khu QTV'),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const QtvScreen()),
                            );
                            _loadData();
                          },
                        ),
                      if (role == 'admin')
                        ElevatedButton.icon(
                          icon: const Icon(Icons.admin_panel_settings),
                          label: const Text('Khu Admin'),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AdminScreen()),
                            );
                            _loadData();
                          },
                        ),
                    ],
                  ),
                  const Divider(height: 28),

                  const Text(
                    'Danh sách truyện đã duyệt',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (_stories.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text('Chưa có truyện nào được duyệt. Hãy đăng truyện từ Khu Tác Giả!'),
                      ),
                    ),
                  ..._stories.map((story) {
                    final authorInfo = story['profiles'] as Map<String, dynamic>?;
                    final authorName = authorInfo?['username'] ?? 'Ẩn danh';
                    final authorRealm = authorInfo?['realm'] ?? '';
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.menu_book)),
                        title: Text(story['title'] ?? ''),
                        subtitle: Text(
                          'Tác giả: $authorName ($authorRealm)\n${story['description'] ?? ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StoryDetailScreen(
                                storyId: story['id'] as int,
                                storyTitle: story['title'] as String,
                              ),
                            ),
                          );
                          _loadData();
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}
