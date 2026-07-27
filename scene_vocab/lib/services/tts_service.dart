import 'package:flutter_tts/flutter_tts.dart';

/// TTS 服务 - 提供英文单词发音功能
class TtsService {
  static final TtsService _instance = TtsService._internal();
  factory TtsService() => _instance;
  TtsService._internal();

  final FlutterTts _flutterTts = FlutterTts();
  bool _initialized = false;
  bool _hasEnglish = false;
  String _errorMessage = '';

  bool get hasEnglish => _hasEnglish;
  String get lastError => _errorMessage;

  // 回调
  void Function()? onStart;
  void Function()? onComplete;
  void Function(String error)? onError;

  /// 初始化 TTS 引擎
  Future<void> init() async {
    if (_initialized) return;

    try {
      // 检查可用的语言
      final languages = await _flutterTts.getLanguages;
      _hasEnglish = languages.any((lang) =>
          lang.toLowerCase().startsWith('en'));

      // 设置语言（优先英语）
      if (_hasEnglish) {
        await _flutterTts.setLanguage('en-US');
      }

      await _flutterTts.setSpeechRate(0.45); // 适中语速
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);

      _flutterTts.setStartHandler(() => onStart?.call());
      _flutterTts.setCompletionHandler(() => onComplete?.call());
      _flutterTts.setErrorHandler((msg) {
        _errorMessage = msg ?? 'TTS error';
        onError?.call(_errorMessage);
      });

      _initialized = true;
    } catch (e) {
      _errorMessage = e.toString();
      _initialized = true; // 标记已尝试初始化，避免重复失败
    }
  }

  /// 朗读单词
  Future<void> speak(String text) async {
    if (!_initialized) await init();
    try {
      await _flutterTts.stop();
      await _flutterTts.speak(text);
    } catch (_) {
      // 发音失败，静默处理
    }
  }

  /// 停止朗读
  Future<void> stop() async {
    try {
      await _flutterTts.stop();
    } catch (_) {}
  }

  /// 设置语速 (0.0 ~ 1.0)
  Future<void> setSpeechRate(double rate) async {
    await _flutterTts.setSpeechRate(rate);
  }

  /// 释放资源
  Future<void> dispose() async {
    try {
      await _flutterTts.stop();
    } catch (_) {}
  }
}
