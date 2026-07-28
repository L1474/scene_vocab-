import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../models/scene.dart';
import '../models/card.dart';
import '../models/captured_word.dart';
import '../models/word.dart';
import '../models/word_book.dart';
import '../services/database_service.dart';
import '../services/ocr_service.dart';
import '../services/dictionary_service.dart';
import '../widgets/word_detail_popup.dart';

/// 新建卡片页面 - 拍照取词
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
  String? _ocrStatus;
  Size? _imageSize;
  bool _showBoxes = true;

  // 词文本编辑 {originalText: editedText}
  final Map<String, String> _wordEdits = {};
  // 释义 {wordText: meaning}
  final Map<String, String> _meanings = {};
  // 多选 {wordText: selected}
  final Set<String> _selected = {};

  OcrEngine get _engine => _ocrService.engine;
  set _engine(OcrEngine e) => setState(() => _ocrService.engine = e);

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
      maxWidth: 1920,
      maxHeight: 1920,
    );
    if (image == null) return;

    setState(() {
      _isScanning = true;
      _imagePath = image.path;
      _ocrWords = [];
      _wordEdits.clear();
      _meanings.clear();
      _selected.clear();
      _ocrStatus = null;
    });

    // 加载图片尺寸
    await _loadImageSize();

    // OCR
    final words = await _ocrService.recognizeFromPath(
      image.path,
      onStatus: (msg) {
        if (mounted) setState(() => _ocrStatus = msg);
      },
    );

    if (mounted) {
      setState(() {
        _ocrWords = words;
        _isScanning = false;
        _ocrStatus = null;
      });
    }

    // 后台并行查释义
    _lookupMeanings(words);
  }

  Future<void> _loadImageSize() async {
    if (_imagePath == null) return;
    try {
      final file = File(_imagePath!);
      if (!file.existsSync()) return;
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      if (mounted) {
        setState(() {
          _imageSize = Size(image.width.toDouble(), image.height.toDouble());
        });
      }
      image.dispose();
      codec.dispose();
    } catch (_) {}
  }

  Future<void> _lookupMeanings(List<OcrWord> words) async {
    final wordTexts = words.map((w) => w.text).toList();
    final meanings = await _dictService.batchLookup(wordTexts);
    if (mounted && meanings.isNotEmpty) {
      setState(() {
        for (final w in words) {
          if (meanings.containsKey(w.text)) {
            _meanings[w.text] = meanings[w.text]!;
          }
        }
      });
    }
  }

  String _displayText(OcrWord w) => _wordEdits[w.text] ?? w.text;
  String _getMeaning(OcrWord w) => _meanings[w.text] ?? '';
  bool _isSelected(OcrWord w) => _selected.contains(w.text);

  void _toggleSelect(OcrWord w) {
    setState(() {
      if (_selected.contains(w.text)) {
        _selected.remove(w.text);
      } else {
        _selected.add(w.text);
      }
    });
  }

  void _selectAll() {
    setState(() {
      if (_selected.length == _ocrWords.length) {
        _selected.clear();
      } else {
        _selected.addAll(_ocrWords.map((w) => w.text));
      }
    });
  }

  void _deleteSelected() {
    setState(() {
      _ocrWords.removeWhere((w) => _selected.contains(w.text));
      for (final t in _selected) {
        _wordEdits.remove(t);
        _meanings.remove(t);
      }
      _selected.clear();
    });
  }

  void _deleteWord(OcrWord w) {
    setState(() {
      _ocrWords.removeWhere((x) => x.text == w.text);
      _wordEdits.remove(w.text);
      _meanings.remove(w.text);
      _selected.remove(w.text);
    });
  }

  Future<void> _addToWordBook(OcrWord w) async {
    List<WordBook> books = [];
    try {
      final scenes = await _dbService.getScenes();
      for (final s in scenes) {
        if (s.id != null) {
          books.addAll(await _dbService.getWordBooks(s.id!));
        }
      }
    } catch (_) {}

    if (!mounted) return;

    if (books.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在场景的「单词本」标签中创建单词本')),
      );
      return;
    }

    final selectedBookId = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('选择单词本'),
        children: books.map((book) => SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, book.id),
          child: Text(book.name),
        )).toList(),
      ),
    );

    if (selectedBookId == null || !mounted) return;

    final wordText = _displayText(w);

    // 确保有 Word 实体
    int? wordId;
    final existing = await _dbService.findWordByText(wordText);
    if (existing != null) {
      wordId = existing.id;
    } else {
      final word = Word(
        wordText: wordText,
        meaning: _meanings[w.text] ?? '',
        createdAt: DateTime.now().toIso8601String(),
      );
      wordId = await _dbService.insertWord(word);
    }

    if (wordId != null) {
      await _dbService.addWordToBook(selectedBookId, wordId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"$wordText" 已加入单词本')),
        );
      }
    }
  }

  void _showWordDetail(OcrWord w) {
    final wordText = _displayText(w);
    WordDetailPopup.show(
      context,
      wordText: wordText,
      meaning: _meanings[w.text] ?? '',
    );
  }

  /// 缩放取词框坐标
  Rect _scaleRect(OcrWord w, Size displaySize) {
    if (_imageSize == null || !w.hasRect) {
      return Rect.fromLTWH(
          w.rectLeft ?? 0, w.rectTop ?? 0, w.rectWidth ?? 40, w.rectHeight ?? 20);
    }
    final scaleX = displaySize.width / _imageSize!.width;
    final scaleY = displaySize.height / _imageSize!.height;
    return Rect.fromLTWH(
      w.rectLeft! * scaleX,
      w.rectTop! * scaleY,
      w.rectWidth! * scaleX,
      w.rectHeight! * scaleY,
    );
  }

  Future<void> _saveCard() async {
    if (_imagePath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先拍照或选图')),
      );
      return;
    }

    setState(() => _isSaving = true);

    final cardName = _nameController.text.trim().isEmpty
        ? DateFormat('yyyy-MM-dd').format(DateTime.now())
        : _nameController.text.trim();
    final now = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

    final card = SceneCard(
      sceneId: widget.scene.id!,
      name: cardName,
      imagePath: _imagePath,
      createdAt: now,
    );
    final cardId = await _dbService.insertCard(card);

    if (_ocrWords.isNotEmpty) {
      final cws = _ocrWords.map((w) {
        final displayText = _displayText(w);
        final meaning = _meanings[w.text] ?? '';
        return CapturedWord(
          cardId: cardId,
          wordText: displayText,
          meaning: meaning.isNotEmpty ? meaning : null,
          rectLeft: w.rectLeft,
          rectTop: w.rectTop,
          rectWidth: w.rectWidth,
          rectHeight: w.rectHeight,
          createdAt: now,
        );
      }).toList();
      await _dbService.insertCapturedWords(cws);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已创建卡片 "$cardName"，${_ocrWords.length} 个词')),
      );
      Navigator.pop(context, true);
    }
  }

  // ======================== UI ========================

  String _engineLabel(OcrEngine e) {
    switch (e) {
      case OcrEngine.auto:
        return '自动';
      case OcrEngine.mlKit:
        return 'ML Kit';
      case OcrEngine.tesseract:
        return '离线';
    }
  }

  IconData _engineIcon(OcrEngine e) {
    switch (e) {
      case OcrEngine.auto:
        return Icons.auto_awesome;
      case OcrEngine.mlKit:
        return Icons.cloud;
      case OcrEngine.tesseract:
        return Icons.memory;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasImage = _imagePath != null;
    final hasWords = _ocrWords.isNotEmpty && !_isScanning;
    final hasSelection = _selected.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text('拍照取词 - ${widget.scene.name}'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ===== 拍照区域 =====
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
                        const Spacer(),
                        // 引擎切换
                        PopupMenuButton<OcrEngine>(
                          initialValue: _engine,
                          onSelected: (e) => _engine = e,
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: OcrEngine.auto,
                              child: Row(children: [
                                const Icon(Icons.auto_awesome, size: 18),
                                const SizedBox(width: 8),
                                Text('自动（推荐）'),
                              ]),
                            ),
                            PopupMenuItem(
                              value: OcrEngine.mlKit,
                              child: Row(children: [
                                const Icon(Icons.cloud, size: 18),
                                const SizedBox(width: 8),
                                Text('ML Kit'),
                              ]),
                            ),
                            PopupMenuItem(
                              value: OcrEngine.tesseract,
                              child: Row(children: [
                                const Icon(Icons.memory, size: 18),
                                const SizedBox(width: 8),
                                Text('离线引擎'),
                              ]),
                            ),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              border: Border.all(color: theme.colorScheme.outline),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_engineLabel(_engine), style: theme.textTheme.labelSmall),
                                const SizedBox(width: 2),
                                Icon(Icons.arrow_drop_down, size: 16,
                                    color: theme.colorScheme.secondary),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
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
                    ]),
                  ],
                ),
              ),
            ),

            // ===== 图片预览 + 取词框 + 识别状态 =====
            if (hasImage) ...[
              const SizedBox(height: 12),
              _buildImageArea(theme),
            ],

            // ===== 卡片名称 =====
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

            // ===== 词列表 =====
            if (hasWords) ...[
              const SizedBox(height: 16),
              // 工具栏
              Row(children: [
                Icon(Icons.list_alt, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text('识别到的单词（${_ocrWords.length}）',
                    style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.primary)),
                const Spacer(),
                if (hasSelection)
                  IconButton(
                    onPressed: _deleteSelected,
                    icon: const Icon(Icons.delete, size: 20),
                    color: Colors.red,
                    tooltip: '删除选中',
                  ),
                TextButton(
                  onPressed: _selectAll,
                  child: Text(
                    _selected.length == _ocrWords.length && _ocrWords.isNotEmpty
                        ? '取消全选'
                        : '全选',
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              ..._ocrWords.map((w) => _buildWordRow(theme, w, key: ValueKey(w.text))),
            ],

            const SizedBox(height: 24),

            // ===== 保存 =====
            FilledButton.icon(
              onPressed: _isSaving ? null : _saveCard,
              icon: _isSaving
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save),
              label: Text(_isSaving ? '保存中...' : '保存卡片'),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageArea(ThemeData theme) {
    return LayoutBuilder(builder: (context, constraints) {
      final displayW = constraints.maxWidth;
      double displayH = 300;
      if (_imageSize != null && _imageSize!.width > 0) {
        displayH = displayW * _imageSize!.height / _imageSize!.width;
      }

      return Stack(children: [
        // 可缩放图片 + 取词框
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: InteractiveViewer(
            minScale: 1.0,
            maxScale: 4.0,
            child: SizedBox(
              width: displayW,
              height: displayH,
              child: Stack(children: [
                Image.file(
                  File(_imagePath!),
                  fit: BoxFit.fill,
                  width: displayW,
                  height: displayH,
                  errorBuilder: (_, __, ___) =>
                      const SizedBox(height: 200, child: Center(child: Text('图片加载失败'))),
                ),
                // OCR 取词框
                if (_showBoxes && !_isScanning)
                  ..._ocrWords.where((w) => w.hasRect).map((w) {
                    final rect = _scaleRect(w, Size(displayW, displayH));
                    return Positioned(
                      left: rect.left,
                      top: rect.top,
                      width: rect.width,
                      height: rect.height,
                      child: GestureDetector(
                        onTap: () => _showWordDetail(w),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: theme.colorScheme.primary.withValues(alpha: 0.8),
                              width: 0.5,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ]),
            ),
          ),
        ),

        // 加载中 / 提示（不参与缩放）
        if (!_isScanning || _ocrStatus != null)
          Positioned(
            bottom: 8, right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              child: _isScanning
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(width: 12, height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white)),
                      const SizedBox(width: 6),
                      Text(_ocrStatus ?? '识别中...',
                          style: theme.textTheme.labelSmall?.copyWith(color: Colors.white)),
                    ])
                  : Text(
                      _showBoxes ? '点击取词框查看详情' : '显示取词框',
                      style: theme.textTheme.labelSmall?.copyWith(color: Colors.white),
                    ),
            ),
          ),
      ]);
    });
  }

  Widget _buildWordRow(ThemeData theme, OcrWord w, {Key? key}) {
    final text = _displayText(w);
    final meaning = _getMeaning(w);

    return Card(
      key: key,
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(children: [
          // 多选
          Checkbox(
            value: _isSelected(w),
            onChanged: (_) => _toggleSelect(w),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),

          // 单词（可编辑）
          Expanded(
            flex: 3,
            child: TextFormField(
              initialValue: text,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: UnderlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(vertical: 4),
              ),
              onChanged: (val) {
                if (val.trim().isNotEmpty && val.trim() != w.text) {
                  _wordEdits[w.text] = val.trim();
                } else {
                  _wordEdits.remove(w.text);
                }
              },
            ),
          ),

          const SizedBox(width: 8),

          // 释义
          Expanded(
            flex: 4,
            child: Text(
              meaning.isNotEmpty ? meaning : '—',
              style: theme.textTheme.bodySmall?.copyWith(
                color: meaning.isNotEmpty
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.outline,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),

          // 操作按钮
          IconButton(
            onPressed: () => _addToWordBook(w),
            icon: const Icon(Icons.playlist_add, size: 18),
            tooltip: '加入单词本',
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            onPressed: () => _showWordDetail(w),
            icon: Icon(Icons.info_outline, size: 18,
                color: theme.colorScheme.secondary),
            tooltip: '查看详情',
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            onPressed: () => _deleteWord(w),
            icon: const Icon(Icons.close, size: 18),
            color: theme.colorScheme.error,
            tooltip: '删除',
            visualDensity: VisualDensity.compact,
          ),
        ]),
      ),
    );
  }
}
