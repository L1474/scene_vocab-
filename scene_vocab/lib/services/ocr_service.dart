import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// OCR 识别结果中的单个词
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
      rectLeft != null &&
      rectTop != null &&
      rectWidth != null &&
      rectHeight != null;

  @override
  String toString() => text;
}

/// OCR 服务 - 使用 Google ML Kit + 图片预处理
///
/// 预处理管道：灰度化 → 对比度增强 → 自适应二值化 → 去噪
/// 可有效提升反光、低对比度场景下的识别率
class OcrService {
  static final OcrService _instance = OcrService._internal();
  factory OcrService() => _instance;
  OcrService._internal();

  final ImagePicker _imagePicker = ImagePicker();
  TextRecognizer? _textRecognizer;

  TextRecognizer _getRecognizer() {
    _textRecognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
    return _textRecognizer!;
  }

  /// 从相机拍摄并识别
  Future<List<OcrWord>> captureTextFromCamera() async {
    final XFile? image = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
    );
    if (image == null) return [];
    return await recognizeFromPath(image.path);
  }

  /// 从相册选择并识别
  Future<List<OcrWord>> pickImageAndRecognize() async {
    final XFile? image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (image == null) return [];
    return await recognizeFromPath(image.path);
  }

  /// 从指定路径识别（自动预处理）
  Future<List<OcrWord>> recognizeFromPath(String imagePath) async {
    // 预处理图片用于 OCR
    final processedPath = await _preprocessImage(imagePath);

    // 用预处理后的图片做 OCR
    final words = await _recognizeFromImage(processedPath);
    return words;
  }

  // ==================== 图片预处理 ====================

  /// 图片预处理管道
  ///
  /// 灰度化 → 增强对比度 → 自适应二值化 → 去噪
  /// 返回预处理后的临时文件路径
  Future<String> _preprocessImage(String imagePath) async {
    try {
      final file = File(imagePath);
      final bytes = await file.readAsBytes();
      final original = img.decodeImage(bytes);
      if (original == null) return imagePath;

      // 1. 灰度化
      var processed = img.grayscale(original);

      // 2. 增强对比度（拉大字迹与背景的差距）
      processed = img.contrast(processed, 1.5) ?? processed;

      // 3. 自适应二值化 — 将图片转为纯黑白，有效消除反光和阴影
      //    先轻微模糊去噪
      processed = img.gaussianBlur(processed, 1);

      //    然后应用自适应阈值
      processed = _adaptiveThreshold(processed, blockSize: 15, c: 5);

      // 4. 编码输出
      final outputBytes = img.encodePng(processed);
      final tmpDir = await getTemporaryDirectory();
      final tmpFile = File('${tmpDir.path}/ocr_preprocessed.png');
      await tmpFile.writeAsBytes(outputBytes);

      return tmpFile.path;
    } catch (_) {
      // 预处理失败时回退到原图
      return imagePath;
    }
  }

  /// 自适应阈值二值化
  ///
  /// 对每个像素，以其周围 blockSize×blockSize 区域的均值减去常量 c 作为阈值
  /// 像素 > 阈值 → 白色，否则 → 黑色
  img.Image _adaptiveThreshold(img.Image src, {int blockSize = 15, int c = 5}) {
    final dst = img.Image(src.width, src.height);
    final half = blockSize ~/ 2;
    // 先计算积分图加速均值计算
    final integral = _buildIntegralImage(src);

    for (int y = 0; y < src.height; y++) {
      for (int x = 0; x < src.width; x++) {
        // 计算以 (x, y) 为中心的 blockSize×blockSize 区域的均值
        final x1 = (x - half).clamp(0, src.width - 1);
        final y1 = (y - half).clamp(0, src.height - 1);
        final x2 = (x + half).clamp(0, src.width - 1);
        final y2 = (y + half).clamp(0, src.height - 1);

        final area = (x2 - x1 + 1) * (y2 - y1 + 1);
        final sum = _getIntegralSum(integral, x1, y1, x2, y2);
        final mean = sum ~/ area;
        final threshold = mean - c;

        final pixel = src.getPixel(x, y);
        final luminance = img.getLuminance(pixel);
        final value = luminance > threshold ? 255 : 0;

        final color = img.getColor(value, value, value);
        dst.setPixel(x, y, color);
      }
    }
    return dst;
  }

  /// 构建积分图（用于快速计算矩形区域像素和）
  List<List<int>> _buildIntegralImage(img.Image src) {
    final h = src.height;
    final w = src.width;
    final integral = List.generate(h + 1, (_) => List.filled(w + 1, 0));

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final pixel = src.getPixel(x, y);
        final lum = img.getLuminance(pixel);
        integral[y + 1][x + 1] = lum +
            integral[y][x + 1] +
            integral[y + 1][x] -
            integral[y][x];
      }
    }
    return integral;
  }

  int _getIntegralSum(List<List<int>> integral, int x1, int y1, int x2, int y2) {
    return integral[y2 + 1][x2 + 1] -
        integral[y1][x2 + 1] -
        integral[y2 + 1][x1] +
        integral[y1][x1];
  }

  // ==================== OCR 识别 ====================

  Future<List<OcrWord>> _recognizeFromImage(String imagePath) async {
    try {
      return await _doRecognize(imagePath);
    } catch (_) {
      try {
        return await _doRecognize(imagePath);
      } catch (_) {
        return [];
      }
    }
  }

  Future<List<OcrWord>> _doRecognize(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final recognizer = _getRecognizer();
    final RecognizedText recognizedText =
        await recognizer.processImage(inputImage);

    final List<OcrWord> words = [];

    for (final block in recognizedText.blocks) {
      for (final line in block.lines) {
        for (final element in line.elements) {
          final text = element.text.trim();
          if (text.isNotEmpty && _isValidEnglishWord(text)) {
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
    }

    return _filterWords(words);
  }

  List<OcrWord> _filterWords(List<OcrWord> words) {
    final seen = <String>{};
    final filtered = <OcrWord>[];

    for (final word in words) {
      final key = word.text.toLowerCase();
      if (!seen.contains(key) && key.length >= 2) {
        seen.add(key);
        filtered.add(word);
      }
    }

    return filtered;
  }

  bool _isValidEnglishWord(String text) {
    final regex = RegExp(r"^[a-zA-Z]+(?:[-'][a-zA-Z]+)*$");
    return regex.hasMatch(text) && text.length >= 2;
  }

  Future<void> dispose() async {
    if (_textRecognizer != null) {
      await _textRecognizer!.close();
      _textRecognizer = null;
    }
  }
}
