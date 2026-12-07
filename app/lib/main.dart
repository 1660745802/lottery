import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/store.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const PiaoJiaApp());
}

class PiaoJiaApp extends StatefulWidget {
  const PiaoJiaApp({super.key});

  @override
  State<PiaoJiaApp> createState() => _PiaoJiaAppState();
}

class _PiaoJiaAppState extends State<PiaoJiaApp> {
  final AppState _state = AppState();

  @override
  void initState() {
    super.initState();
    _state.init();
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  ThemeMode get _mode => switch (_state.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _state,
      builder: (context, _) {
        return MaterialApp(
          title: '票夹',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: _mode,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final media = MediaQuery.of(context);
            final dark = Theme.of(context).brightness == Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
                systemNavigationBarColor: context.c.bgLift,
                systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
              ),
              child: MediaQuery(
                data: media.copyWith(
                  textScaler: media.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.15),
                ),
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: _state.ready ? AppShell(state: _state) : const _Splash(),
        );
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.c.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [context.c.red, context.c.red.withValues(alpha: 0.75)],
                ),
              ),
              child: const Icon(Icons.confirmation_number_rounded, color: Colors.white, size: 30),
            ),
            const SizedBox(height: 16),
            Text('票夹',
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800, color: context.c.ink, letterSpacing: 3)),
          ],
        ),
      ),
    );
  }
}
