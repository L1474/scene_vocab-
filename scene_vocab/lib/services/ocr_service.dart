import 'dart:io';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:path_provider/path_provider.dart';

/// OCR 引擎
enum OcrEngine { auto, mlKit, tesseract }

/// OCR 识别结果
class OcrWord {
  final String text;
  final String? language;
  final double confidence;
  final double? rectLeft;
  final double? rectTop;
  final double? rectWidth;
  final double? rectHeight;

  OcrWord({
    required this.text,
    this.language,
    this.confidence = 0.0,
    this.rectLeft,
    this.rectTop,
    this.rectWidth,
    this.rectHeight,
  });

  bool get hasRect =>
      rectLeft != null && rectTop != null && rectWidth != null && rectHeight != null;

  @override
  String toString() => text;
}

/// 状态回调
typedef OcrStatusCallback = void Function(String message);

/// OCR 服务
class OcrService {
  static final OcrService _instance = OcrService._internal();
  factory OcrService() => _instance;
  OcrService._internal();

  final ImagePicker _imagePicker = ImagePicker();
  TextRecognizer? _textRecognizer;

  OcrEngine engine = OcrEngine.auto;

  String? _tessdataPath;
  bool _tessdataReady = false;
  bool _tessdataInitFailed = false;

  /// 初始化 Tesseract 训练数据
  Future<void> _initTessdata() async {
    if (_tessdataReady || _tessdataInitFailed) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      _tessdataPath = '${dir.path}/tessdata';
      final tessDir = Directory(_tessdataPath!);
      if (!await tessDir.exists()) {
        await tessDir.create(recursive: true);
      }

      final engFile = File('${_tessdataPath!}/eng.traineddata');
      if (!await engFile.exists()) {
        final data = await rootBundle.load('assets/tessdata/eng.traineddata');
        await engFile.writeAsBytes(data.buffer.asUint8List());
      }
      _tessdataReady = true;
      print('[OCR] Tesseract data ready at $_tessdataPath');
    } catch (e) {
      _tessdataInitFailed = true;
      print('[OCR] Tesseract init failed: $e');
    }
  }

  TextRecognizer _getRecognizer() {
    _textRecognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
    return _textRecognizer!;
  }

  /// 从相机拍摄
  Future<List<OcrWord>> captureTextFromCamera({OcrStatusCallback? onStatus}) async {
    final XFile? image = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
      maxWidth: 1920,
      maxHeight: 1920,
    );
    if (image == null) return [];
    return await _recognize(image.path, onStatus: onStatus);
  }

  /// 从相册选择
  Future<List<OcrWord>> pickImageAndRecognize({OcrStatusCallback? onStatus}) async {
    final XFile? image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 1920,
      maxHeight: 1920,
    );
    if (image == null) return [];
    return await _recognize(image.path, onStatus: onStatus);
  }

  /// 从路径识别
  Future<List<OcrWord>> recognizeFromPath(String imagePath, {OcrStatusCallback? onStatus}) async {
    return await _recognize(imagePath, onStatus: onStatus);
  }

  Future<List<OcrWord>> _recognize(String imagePath, {OcrStatusCallback? onStatus}) async {
    // 手动离线模式
    if (engine == OcrEngine.tesseract) {
      onStatus?.call('Tesseract 识别中...');
      return await _runTesseract(imagePath);
    }

    // 手动 ML Kit 模式
    if (engine == OcrEngine.mlKit) {
      return await _runMlKit(imagePath);
    }

    // 自动模式：ML Kit 优先
    final result = await _runMlKit(imagePath);

    if (result.isNotEmpty) return result;

    // 降级 Tesseract
    onStatus?.call('ML Kit 未识别到文字，尝试离线引擎...');
    return await _runTesseract(imagePath);
  }

  /// ML Kit 识别（原始逻辑）
  Future<List<OcrWord>> _runMlKit(String imagePath) async {
    try {
      final file = File(imagePath);
      if (!await file.exists()) return [];

      final inputImage = InputImage.fromFilePath(imagePath);
      final recognizer = _getRecognizer();
      final recognizedText = await recognizer.processImage(inputImage);

      final words = <OcrWord>[];
      for (final block in recognizedText.blocks) {
        for (final line in block.lines) {
          for (final element in line.elements) {
            final text = element.text.trim();
            if (text.isEmpty || text.length < 2) continue;
            if (!text.contains(RegExp(r'[a-zA-Z]'))) continue;

            final rect = element.boundingBox;
            words.add(OcrWord(
              text: text.toLowerCase(),
              language: element.recognizedLanguages.isNotEmpty
                  ? element.recognizedLanguages.first
                  : null,
              confidence: element.confidence ?? 0.0,
              rectLeft: rect.left,
              rectTop: rect.top,
              rectWidth: rect.width,
              rectHeight: rect.height,
            ));
          }
        }
      }

      // 去重
      final seen = <String>{};
      final filtered = <OcrWord>[];
      for (final w in words) {
        if (!seen.contains(w.text)) {
          seen.add(w.text);
          filtered.add(w);
        }
      }
      return filtered;
    } catch (e) {
      print('[OCR] ML Kit error: $e');
      return [];
    }
  }

  /// Tesseract 识别
  Future<List<OcrWord>> _runTesseract(String imagePath) async {
    await _initTessdata();
    if (!_tessdataReady || _tessdataPath == null) {
      print('[OCR] Tesseract not ready');
      return [];
    }

    try {
      print('[OCR] Tesseract starting: $imagePath tessdata=$_tessdataPath');
      final text = await FlutterTesseractOcr.extractText(
        imagePath,
        language: 'eng',
        args: {
          'tessdata': _tessdataPath!,
        },
      );
      print('[OCR] Tesseract raw output length: ${text.length}');
      print('[OCR] Tesseract first 200 chars: ${text.substring(0, text.length.clamp(0, 200))}');

      if (text.trim().isEmpty) return [];

      final words = <OcrWord>[];
      final seen = <String>{};
      for (final line in text.split('\n')) {
        for (final token in line.split(RegExp(r'\s+'))) {
          final clean = token.trim().replaceAll(RegExp(r'[^a-zA-Z]'), '').toLowerCase();
          if (clean.length < 2) continue;
          if (!seen.contains(clean)) {
            seen.add(clean);
            words.add(OcrWord(text: clean, confidence: 0.7));
          }
        }
      }
      print('[OCR] Tesseract found ${words.length} words');
      return words;
    } catch (e) {
      print('[OCR] Tesseract error: $e');
      return [];
    }
  }

  Future<void> dispose() async {
    if (_textRecognizer != null) {
      await _textRecognizer!.close();
      _textRecognizer = null;
    }
  }
}
