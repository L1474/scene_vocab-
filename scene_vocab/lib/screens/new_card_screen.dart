import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../models/scene.dart';
import '../models/card.dart';
import '../models/captured_word.dart';
import '../services/database_service.dart';
import '../services/ocr_service.dart';
import '../services/dictionary_service.dart';

/// 新建卡片页面 - 拍照取词流程
///
/// 1. 拍照 / 选择图片
/// 2. OCR 自动识别文字并标注取词框
/// 3. 用户命名卡片（默认使用日期）
/// 4. 保存卡片及取词结果
class NewCardScreen extends StatefulWidget {
  final Scene scene;

  const NewCardScreen({super.key, required this.scene});

  @override
  State<NewCardScreen> createState() => _NewCardScreenState();
}

class _NewCardScreenState extends State<NewCardScreen> {
  final _dbService = DatabaseService();
  final _ocrService = OcrService();
  final _dictService = DictionaryService();
  final _nameController = TextEditingController();

  List<OcrWord> _ocrWords = [];
  bool _isScanning = false;
  bool _isSaving = false;
  String? _imagePath;
  // 编辑后的释义映射 {wordText: meaning}
  final Map<String, String> _meaningEdits = {};

  @override
  void initState() {
    super.initState();
    _nameController.text = DateFormat('yyyy-MM-dd').format(DateTime.now());
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: source,
      imageQuality: 90,
    );
    if (image == null) return;

    setState(() {
      _isScanning = true;
      _imagePath = image.path;
      _ocrWords = [];
      _meaningEdits.clear();
    });

    // OCR 识别
    final words = await _ocrService.recognizeFromPath(image.path);

    // 自动查释义
    for (final w in words) {
      if (_meaningEdits.containsKey(w.text)) continue;
      final result = await _dictService.lookup(w.text);
      if (result != null) {
        _meaningEdits[w.text] = result.meaning;
      }
    }

    if (mounted) {
      setState(() {
        _ocrWords = words;
        _isScanning = false;
      });
    }
  }

  String _getMeaning(String wordText) {
    return _meaningEdits[wordText] ?? '';
  }

  Future<void> _saveCard() async {
    if (_imagePath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先拍照或选择图片')),
      );
      return;
    }

    setState(() => _isSaving = true);

    final cardName = _nameController.text.trim().isEmpty
        ? DateFormat('yyyy-MM-dd').format(DateTime.now())
        : _nameController.text.trim();

    final now = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

    // 创建卡片
    final card = SceneCard(
      sceneId: widget.scene.id!,
      name: cardName,
      imagePath: _imagePath,
      createdAt: now,
    );
    final cardId = await _dbService.insertCard(card);

    // 创建取词
    if (_ocrWords.isNotEmpty) {
      final cws = _ocrWords.map((w) => CapturedWord(
        cardId: cardId,
        wordText: w.text,
        meaning: _meaningEdits[w.text]?.isNotEmpty == true
            ? _meaningEdits[w.text]
            : null,
        rectLeft: w.rectLeft,
        rectTop: w.rectTop,
        rectWidth: w.rectWidth,
        rectHeight: w.rectHeight,
        createdAt: now,
      )).toList();
      await _dbService.insertCapturedWords(cws);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已创建卡片 "$cardName"，识别 ${_ocrWords.length} 个词')),
      );
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasImage = _imagePath != null;

    return Scaffold(
      appBar: AppBar(
        title: Text('拍照取词 - ${widget.scene.name}'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 拍照区域
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.camera_alt, color: theme.colorScheme.primary),
                        const SizedBox(width: 8),
                        Text('拍照取词', style: theme.textTheme.titleSmall),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickImage(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt),
                            label: const Text('拍照'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickImage(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library),
                            label: const Text('相册'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // 图片预览
            if (hasImage) ...[
              const SizedBox(height: 12),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 图片
                    Image.file(
                      File(_imagePath!),
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        height: 200,
                        child: Center(child: Text('图片加载失败')),
                      ),
                    ),
                    // 扫描状态
                    if (_isScanning)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Column(
                          children: [
                            LinearProgressIndicator(),
                            SizedBox(height: 8),
                            Text('正在识别文字...'),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],

            // 卡片名称
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: '卡片名称',
                hintText: '不填写则使用日期命名',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.label),
              ),
            ),

            // 识别结果
            if (_ocrWords.isNotEmpty && !_isScanning) ...[
              const SizedBox(height: 16),
              Text(
                '识别到的单词（${_ocrWords.length}）',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              ..._ocrWords.map((w) => _OcrWordEditor(
                    word: w.text,
                    meaning: _getMeaning(w.text),
                    onMeaningChanged: (meaning) {
                      _meaningEdits[w.text] = meaning;
                    },
                  )),
            ],

            const SizedBox(height: 24),

            // 保存按钮
            FilledButton.icon(
              onPressed: _isSaving ? null : _saveCard,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save),
              label: Text(_isSaving ? '保存中...' : '保存卡片'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// OCR 词条编辑器 — 显示单词 + 可编辑释义
class _OcrWordEditor extends StatelessWidget {
  final String word;
  final String meaning;
  final ValueChanged<String> onMeaningChanged;

  const _OcrWordEditor({
    required this.word,
    required this.meaning,
    required this.onMeaningChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                word,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 5,
              child: TextField(
                controller: TextEditingController(text: meaning),
                onChanged: onMeaningChanged,
                decoration: const InputDecoration(
                  hintText: '释义',
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                ),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
