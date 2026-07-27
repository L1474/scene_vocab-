import 'package:flutter/material.dart';
import 'screens/scenes_screen.dart';
import 'services/database_service.dart';
import 'services/dictionary_service.dart';
import 'services/tts_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 预初始化服务
  await DatabaseService().database;
  final stardictReady = await DictionaryService().init();
  await TtsService().init();

  runApp(SceneVocabApp(stardictReady: stardictReady));
}

/// 场景记词 App
class SceneVocabApp extends StatelessWidget {
  final bool stardictReady;

  const SceneVocabApp({super.key, this.stardictReady = false});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '场景记词',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
        brightness: Brightness.light,
        appBarTheme: const AppBarTheme(
          centerTitle: true,
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
        brightness: Brightness.dark,
        appBarTheme: const AppBarTheme(
          centerTitle: true,
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      themeMode: ThemeMode.system,
      home: const ScenesScreen(),
    );
  }
}
