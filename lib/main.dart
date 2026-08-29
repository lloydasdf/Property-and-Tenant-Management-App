import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'pages/home_page.dart';
import 'theme_service.dart';
import 'list_design.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

// Demo database
  await Supabase.initialize(
    url: 'https://iqyuajxpklztdbgblzww.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImlxeXVhanhwa2x6dGRiZ2Jsend3Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODc4MzYyNzYsImV4cCI6MjEwMzQxMjI3Nn0.6jtdVu_bGqiJR73I7doMZoW1MBRQyzQITa-ujrIIA-c',
  );

  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeService(),
      child: const TenantApp(),
    ),
  );
}

class TenantApp extends StatefulWidget {
  const TenantApp({super.key});

  @override
  State<TenantApp> createState() => _TenantAppState();
}

class _TenantAppState extends State<TenantApp> {
  final client = Supabase.instance.client;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final session = client.auth.currentSession;
      if (session == null) {
        await client.auth.signInAnonymously();
        debugPrint('✅ Anonymous session created (test mode)');
      } else {
        debugPrint('🔁 Restored session for user: ${session.user.id}');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeService = Provider.of<ThemeService>(context);

    // ✅ Define Custom Light Scheme for better chart colors
    final lightTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF00529B),
        brightness: Brightness.light,
        // Override generated colors for more vibrancy
        primaryContainer: const Color(0xFF00529B).withOpacity(0.8), 
        errorContainer: Colors.red.shade100,
        onErrorContainer: Colors.red.shade900,
      ),
      extensions: const [ListDesign.light],
      scaffoldBackgroundColor: ListDesign.light.background,
      appBarTheme: AppBarTheme(
        backgroundColor: ListDesign.light.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: ListDesign.light.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: ListDesign.light.cardBorder),
        ),
      ),
    );

    // ✅ Define Dark Theme with soft shadows
    final darkTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF00529B),
        brightness: Brightness.dark,
        // Override for vibrancy in dark mode too
        primaryContainer: const Color(0xFF3F9FFF), 
        errorContainer: Colors.red.shade900.withOpacity(0.5),
        onErrorContainer: Colors.red.shade100,
      ),
      extensions: const [ListDesign.dark],
      scaffoldBackgroundColor: const Color(0xFF121212),
      appBarTheme: AppBarTheme(
        backgroundColor: ListDesign.dark.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        color: ListDesign.dark.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: ListDesign.dark.cardBorder),
        ),
      ),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Leverizaland Inc.',
      themeMode: themeService.themeMode,
      theme: lightTheme,
      darkTheme: darkTheme,
      home: const HomePage(),
    );
  }
}
