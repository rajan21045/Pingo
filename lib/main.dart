import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_screen.dart';
import 'firebase_options.dart';
import 'home_screen.dart';
import 'i18n.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Boot());
}

/// Shows the splash screen while Firebase starts.
class Boot extends StatefulWidget {
  const Boot({super.key});
  @override
  State<Boot> createState() => _BootState();
}

class _BootState extends State<Boot> {
  late final Future<void> _ready = _start();

  Future<void> _start() async {
    // Preference disk I/O is independent of Firebase; run both startup tasks
    // together instead of serializing them on the first frame.
    final results = await Future.wait<Object>([
      Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
      SharedPreferences.getInstance(),
    ]);
    final prefs = results[1] as SharedPreferences;
    appLang.value = prefs.getString('pingo_lang') ?? 'en';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _ready,
    builder: (_, snap) {
      if (snap.connectionState == ConnectionState.done && !snap.hasError) {
        return const PingoApp();
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF0F766E),
          body: Center(
            child: snap.hasError
                ? const Text('Could not start Pingo. Reopen the app.')
                : Image.asset('assets/logo.png', width: 140),
          ),
        ),
      );
    },
  );
}

class PingoApp extends StatefulWidget {
  const PingoApp({super.key});

  @override
  State<PingoApp> createState() => _PingoAppState();
}

class _PingoAppState extends State<PingoApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString('pingo_theme');
    if (!mounted) return;
    setState(() {
      _themeMode = saved == 'dark'
          ? ThemeMode.dark
          : saved == 'light'
          ? ThemeMode.light
          : ThemeMode.system;
    });
  }

  void setThemeMode(ThemeMode mode) {
    setState(() => _themeMode = mode);
    SharedPreferences.getInstance().then(
      (preferences) => preferences.setString(
        'pingo_theme',
        mode == ThemeMode.dark
            ? 'dark'
            : mode == ThemeMode.light
            ? 'light'
            : 'system',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness brightness) => ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0F766E),
        brightness: brightness,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      visualDensity: VisualDensity.standard,
    );

    return MaterialApp(
      title: 'Pingo',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: _themeMode,
      builder: (_, child) => LangScope(child: child!),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.userChanges(),
        builder: (context, snapshot) {
          final user = snapshot.data;
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (user == null) return const AuthScreen();

          final name = user.displayName?.trim();
          final emailName = user.email?.split('@').first ?? 'Pingo';
          return HomeScreen(
            userName: name?.isNotEmpty == true ? name! : emailName,
            themeMode: _themeMode,
            onThemeModeChanged: setThemeMode,
          );
        },
      ),
    );
  }
}
