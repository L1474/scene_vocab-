import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../models/card.dart';
import '../models/captured_word.dart';
import '../models/word.dart';
import '../models/word_book.dart';
import '../services/database_service.dart';
import '../services/dictionary_service.dart';
import 'word_detail_screen.dart';

/// 卡片详情页 — 图片区域 + 取词列表
///
/// - 图片区域：单击图片切换显示/隐藏取词框，点击取词框弹出单词详情悬浮版
/// - 取词列表：每行展示单词+释义，可加入单词本
class CardDetailScreen extends StatefulWidget {
  final SceneCard card;

  const CardDetailScreen({super.key, required this.card});

  @override
  State<CardDetailScreen> createState() => _CardDetailScreenState();
}

class _CardDetailScreenState extends State<CardDetailScreen> {
  final _dbService = DatabaseService();
  final _dictService = DictionaryService();
  List<CapturedWord> _capturedWords = [];
  List<WordBook> _wordBooks = [];
  bool _loading = true;
  bool _showBoxes = false;
  Size? _originalImageSize; // 原始图片尺寸（像素）

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadImageSize();
  }

  Future<void> _loadImageSize() async {
    if (widget.card.imagePath == null) return;
    try {
      final file = File(widget.card.imagePath!);
      if (!file.existsSync()) return;
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      if (mounted) {
        setState(() {
          _originalImageSize = Size(image.width.toDouble(), image.height.toDouble());
        });
      }
      image.dispose();
      codec.dispose();
    } catch (_) {
      // 忽略图片尺寸读取失败
    }
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final cws = await _dbService.getCapturedWords(widget.card.id!);
    final books = await _dbService.getWordBooks(widget.card.sceneId);
    if (mounted) {
      setState(() {
        _capturedWords = cws;
        _wordBooks = books;
        _loading = false;
      });
    }
  }

  Future<void> _lookupAndUpdateMeaning(CapturedWord cw) async {
    if (cw.meaning != null && cw.meaning!.isNotEmpty) return;
    final result = await _dictService.lookup(cw.wordText);
    if (result != null && mounted) {
      final updated = cw.copyWith(meaning: result.meaning);
      await _dbService.updateCapturedWord(updated);
      _loadData();
    }
  }

  Future<void> _addToWordBook(CapturedWord cw) async {
    if (_wordBooks.isEmpty) {
      final create = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('没有单词本'),
          content: const Text('请先在「单词本」标签页中创建一个单词本。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确定'),
            ),
          ],
        ),
      );
      return;
    }

    // 确保有 Word 实体
    int? wordId = cw.wordId;
    if (wordId == null) {
      final existingWord = await _dbService.findWordByText(cw.wordText);
      if (existingWord != null) {
        wordId = existingWord.id;
      } else {
        final word = Word(
          wordText: cw.wordText,
          meaning: cw.meaning ?? '',
          createdAt: DateTime.now().toIso8601String(),
        );
        wordId = await _dbService.insertWord(word);
      }
      final updated = cw.copyWith(wordId: wordId);
      await _dbService.updateCapturedWord(updated);
    }

    final selectedBookId = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('选择单词本'),
        children: _wordBooks.map((book) => SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, book.id),
          child: Text(book.name),
        )).toList(),
      ),
    );

    if (selectedBookId != null && wordId != null) {
      await _dbService.addWordToBook(selectedBookId, wordId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${cw.wordText}" 已加入单词本')),
        );
      }
    }
  }

  /// 缩放取词框：原始图片坐标 → 显示坐标（返回位置+尺寸）
  Rect _scaleRect(CapturedWord cw, Size displaySize) {
    if (_originalImageSize == null || !cw.hasRect) {
      return Rect.fromLTWH(
          cw.rectLeft ?? 0, cw.rectTop ?? 0, cw.rectWidth ?? 40, cw.rectHeight ?? 20);
    }
    final scaleX = displaySize.width / _originalImageSize!.width;
    final scaleY = displaySize.height / _originalImageSize!.height;
    return Rect.fromLTWH(
      cw.rectLeft! * scaleX,
      cw.rectTop! * scaleY,
      cw.rectWidth! * scaleX,
      cw.rectHeight! * scaleY,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasImage = widget.card.imagePath != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.card.name),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 图片区域
                  if (hasImage) ...[
                    _buildImageArea(theme),
                    const Divider(),
                  ],

                  // 取词列表
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.list_alt, size: 20, color: theme.colorScheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          '取词列表（${_capturedWords.length}）',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_capturedWords.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: Text(
                          '暂无取词记录',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ),
                    )
                  else
                    ..._capturedWords.map((cw) => _CapturedWordRow(
                          capturedWord: cw,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => WordDetailScreen(
                                  wordText: cw.wordText,
                                  meaning: cw.meaning ?? '',
                                ),
                              ),
                            );
                          },
                          onAddToBook: () => _addToWordBook(cw),
                          onLookup: () => _lookupAndUpdateMeaning(cw),
                        )),

                  const SizedBox(height: 16),
                  Divider(color: theme.colorScheme.outlineVariant),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '创建于 ${widget.card.createdAt}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildImageArea(ThemeData theme) {
    return GestureDetector(
      onTap: () => setState(() => _showBoxes = !_showBoxes),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final displayW = constraints.maxWidth;
          // 按比例计算显示高度
          double displayH = 300; // 默认高度
          if (_originalImageSize != null && _originalImageSize!.width > 0) {
            displayH = displayW *
                _originalImageSize!.height / _originalImageSize!.width;
          }

          return Stack(
            children: [
              // 图片
              Image.file(
                File(widget.card.imagePath!),
                fit: BoxFit.contain,
                width: double.infinity,
                errorBuilder: (_, __, ___) => const SizedBox(
                  height: 200,
                  child: Center(child: Text('图片加载失败')),
                ),
              ),

              // OCR 取词框覆盖层 — 透明边框矩形
              if (_showBoxes)
                ..._capturedWords.where((cw) => cw.hasRect).map((cw) {
                  final rect = _scaleRect(cw, Size(displayW, displayH));
                  return Positioned(
                    left: rect.left,
                    top: rect.top,
                    width: rect.width,
                    height: rect.height,
                    child: GestureDetector(
                      onTap: () => _showWordPopup(cw),
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: theme.colorScheme.primary.withValues(alpha: 0.85),
                            width: 0.5,
                          ),
                        ),
                      ),
                    ),
                  );
                }),

              // 提示
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _showBoxes ? '点击取词框查看详情' : '点击图片显示取词框',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showWordPopup(CapturedWord cw) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cw.wordText,
                style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                cw.meaning ?? '(暂未释义)',
                style: Theme.of(ctx).textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _addToWordBook(cw);
                    },
                    icon: const Icon(Icons.playlist_add, size: 16),
                    label: const Text('加入单词本'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => WordDetailScreen(
                            wordText: cw.wordText,
                            meaning: cw.meaning ?? '',
                          ),
                        ),
                      );
                    },
                    child: const Text('查看详情'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('关闭'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 取词行组件
class _CapturedWordRow extends StatelessWidget {
  final CapturedWord capturedWord;
  final VoidCallback onTap;
  final VoidCallback onAddToBook;
  final VoidCallback onLookup;

  const _CapturedWordRow({
    required this.capturedWord,
    required this.onTap,
    required this.onAddToBook,
    required this.onLookup,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasMeaning =
        capturedWord.meaning != null && capturedWord.meaning!.isNotEmpty;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      capturedWord.wordText,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (hasMeaning)
                      Text(
                        capturedWord.meaning!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      Text(
                        '点击查释义',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!hasMeaning)
                    IconButton(
                      onPressed: onLookup,
                      icon: const Icon(Icons.search, size: 20),
                      tooltip: '查词',
                      visualDensity: VisualDensity.compact,
                    ),
                  IconButton(
                    onPressed: onAddToBook,
                    icon: Icon(Icons.playlist_add, size: 20,
                        color: theme.colorScheme.tertiary),
                    tooltip: '加入单词本',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
