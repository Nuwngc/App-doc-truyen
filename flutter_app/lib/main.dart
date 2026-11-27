import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
    );
  }

  runApp(const TruyenTuTienApp());
}

class TruyenTuTienApp extends StatelessWidget {
  const TruyenTuTienApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isConfigured = const String.fromEnvironment('SUPABASE_URL').isNotEmpty;
    final hasSession = isConfigured && Supabase.instance.client.auth.currentSession != null;

    return MaterialApp(
      title: 'Truyện Tu Tiên Audio',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: !isConfigured
          ? const _MissingConfigScreen()
          : (hasSession ? const HomeScreen() : const AuthScreen()),
    );
  }
}

class _MissingConfigScreen extends StatelessWidget {
  const _MissingConfigScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Chưa cấu hình SUPABASE_URL và SUPABASE_ANON_KEY trong GitHub Secrets khi build APK.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
        ),
      ),
    );
  }
}
