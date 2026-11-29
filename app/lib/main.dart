import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'theme/app_theme.dart';
import 'models/cultivation.dart';
import 'screens/library_screen.dart';
import 'screens/offline_audio_screen.dart';
import 'screens/dashboard/role_dashboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  runApp(const TuTienTruyenApp());
}

class TuTienTruyenApp extends StatelessWidget {
  const TuTienTruyenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tu Tiên Truyện',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (_, snapshot) {
        final session = Supabase.instance.client.auth.currentSession;
        if (session == null) return const SimpleLoginScreen();
        return const MainNavigationShell();
      },
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _index = 0;
  String _role = 'user';
  int _exp = 0;
  String _username = 'Đạo Hữu';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    final data = await Supabase.instance.client
        .from('profiles')
        .select('username, role, exp')
        .eq('id', uid)
        .maybeSingle();

    if (data != null && mounted) {
      setState(() {
        _username = data['username'] ?? 'Đạo Hữu';
        _role = data['role'] ?? 'user';
        _exp = data['exp'] ?? 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasManagementRole = _role == 'admin' || _role == 'qtv' || _role == 'author';

    final pages = <Widget>[
      const LibraryScreen(), // Màn hình Thư viện Truyện
      const OfflineAudioScreen(),
      _CultivationProfileView(username: _username, role: _role, exp: _exp, onRefresh: _loadProfile),
      if (hasManagementRole) RoleDashboardScreen(userRole: _role),
    ];

    final navItems = <BottomNavigationBarItem>[
      const BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'Thư viện'),
      const BottomNavigationBarItem(icon: Icon(Icons.headphones), label: 'Offline'),
      const BottomNavigationBarItem(icon: Icon(Icons.auto_awesome), label: 'Động phủ'),
      if (hasManagementRole)
        const BottomNavigationBarItem(icon: Icon(Icons.shield_outlined), label: 'Tổng đàn'),
    ];

    return Scaffold(
      body: IndexedStack(index: _index.clamp(0, pages.length - 1), children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index.clamp(0, navItems.length - 1),
        onTap: (i) => setState(() => _index = i),
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppTheme.surfaceDark,
        selectedItemColor: AppTheme.goldAccent,
        unselectedItemColor: AppTheme.textMuted,
        items: navItems,
      ),
    );
  }
}

class _CultivationProfileView extends StatelessWidget {
  final String username;
  final String role;
  final int exp;
  final VoidCallback onRefresh;

  const _CultivationProfileView({
    required this.username,
    required this.role,
    required this.exp,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final realm = CultivationRealm.fromExp(exp);

    return Scaffold(
      appBar: AppBar(
        title: const Text('ĐỘNG PHỦ TU LUYỆN', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: onRefresh),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            onPressed: () => Supabase.instance.client.auth.signOut(),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(username, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                  '${realm.name}  •  [${role.toUpperCase()}]',
                  style: const TextStyle(color: AppTheme.goldAccent, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: realm.progress(exp),
                    minHeight: 10,
                    backgroundColor: AppTheme.bgDark,
                    color: AppTheme.goldAccent,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Tu vi hiện tại: $exp / ${realm.nextExp} EXP',
                  style: const TextStyle(color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SimpleLoginScreen extends StatefulWidget {
  const SimpleLoginScreen({super.key});

  @override
  State<SimpleLoginScreen> createState() => _SimpleLoginScreenState();
}

class _SimpleLoginScreenState extends State<SimpleLoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;

  Future<void> _auth({required bool isSignUp}) async {
    setState(() => _loading = true);
    try {
      final auth = Supabase.instance.client.auth;
      if (isSignUp) {
        final res = await auth.signUp(email: _emailCtrl.text.trim(), password: _passCtrl.text.trim());
        // Profile được tạo tự động bởi trigger trong Supabase (handle_new_user).
        if (res.session == null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Đăng ký thành công. Hãy kiểm tra email để xác nhận tài khoản.')),
          );
        }
      } else {
        await auth.signInWithPassword(email: _emailCtrl.text.trim(), password: _passCtrl.text.trim());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.auto_stories, size: 56, color: AppTheme.goldAccent),
              const SizedBox(height: 12),
              const Text(
                'TU TIÊN TRUYỆN',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.goldAccent, letterSpacing: 2),
              ),
              const SizedBox(height: 28),
              TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Email')),
              const SizedBox(height: 12),
              TextField(controller: _passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Mật khẩu')),
              const SizedBox(height: 24),
              if (_loading)
                const CircularProgressIndicator()
              else ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.goldAccent, foregroundColor: Colors.black),
                    onPressed: () => _auth(isSignUp: false),
                    child: const Text('Đăng nhập'),
                  ),
                ),
                TextButton(
                  onPressed: () => _auth(isSignUp: true),
                  child: const Text('Chưa có tài khoản? Khai mở động phủ (Đăng ký)'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
