import 'dart:math';
import 'package:flutter/material.dart';
import '../models/word.dart';
import '../models/word_memory.dart';
import '../services/database_service.dart';
import '../services/tts_service.dart';

/// 复习页面 - 卡片翻转式复习
///
/// 从单词本详情页进入，复习该单词本内的所有单词
class ReviewScreen extends StatefulWidget {
  final int sceneId;
  final String sceneName;

  const ReviewScreen({
    super.key,
    required this.sceneId,
    required this.sceneName,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _dbService = DatabaseService();
  final _ttsService = TtsService();
  List<Word> _words = [];
  int _currentIndex = 0;
  bool _showMeaning = false;
  bool _loading = true;
  int _correctCount = 0;
  int _reviewedCount = 0;

  @override
  void initState() {
    super.initState();
    _loadWords();
  }

  Future<void> _loadWords() async {
    // 从该场景的所有单词本中获取单词
    final books = await _dbService.getWordBooks(widget.sceneId);
    final wordSet = <int>{};
    final words = <Word>[];

    for (final book in books) {
      if (book.id != null) {
        final bookWords = await _dbService.getWordsInBook(book.id!);
        for (final w in bookWords) {
          if (w.id != null && !wordSet.contains(w.id)) {
            wordSet.add(w.id!);
            words.add(w);
          }
        }
      }
    }

    if (mounted) {
      setState(() {
        _words = List.from(words)..shuffle(Random());
        _currentIndex = 0;
        _showMeaning = false;
        _loading = false;
        _correctCount = 0;
        _reviewedCount = 0;
      });
    }
  }

  void _revealMeaning() {
    setState(() => _showMeaning = true);
    _ttsService.speak(_words[_currentIndex].wordText);
  }

  Future<void> _markResult(bool known) async {
    final word = _words[_currentIndex];

    // 更新记忆状态
    final existing = await _dbService.getWordMemory(word.wordText);
    final memory = WordMemory(
      id: existing?.id,
      word: word.wordText,
      memoryLevel: known
          ? ((existing?.memoryLevel ?? 0) + 1).clamp(0, 4)
          : ((existing?.memoryLevel ?? 0) - 1).clamp(0, 4),
      reviewCount: (existing?.reviewCount ?? 0) + 1,
      lastReviewed: DateTime.now().toIso8601String(),
    );
    await _dbService.updateWordMemory(memory);

    if (known) _correctCount++;
    _reviewedCount++;

    if (_currentIndex < _words.length - 1) {
      setState(() {
        _currentIndex++;
        _showMeaning = false;
      });
    } else {
      _showCompletionDialog();
    }
  }

  void _showCompletionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('复习完成！'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.celebration, size: 48, color: Colors.amber),
            const SizedBox(height: 16),
            Text('本次复习 $_reviewedCount 个单词'),
            Text('正确 $_correctCount / $_reviewedCount'),
            if (_words.isNotEmpty)
              Text(
                '正确率 ${(_correctCount * 100 / _reviewedCount).toStringAsFixed(0)}%',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _loadWords();
            },
            child: const Text('再来一轮'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('复习')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_words.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('复习')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.quiz_outlined,
                  size: 48, color: theme.colorScheme.outline),
              const SizedBox(height: 16),
              Text('没有可复习的单词', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text('请先将单词加入单词本',
                  style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      );
    }

    final word = _words[_currentIndex];

    return Scaffold(
      appBar: AppBar(title: Text('复习 - ${widget.sceneName}')),
      body: Column(
        children: [
          // 进度条
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                LinearProgressIndicator(
                  value: _reviewedCount / _words.length,
                ),
                const SizedBox(height: 8),
                Text(
                  '${_currentIndex + 1} / ${_words.length}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),

          // 卡片
          Expanded(
            child: GestureDetector(
              onTap: _revealMeaning,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: _showMeaning
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: theme.shadowColor.withValues(alpha: 0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: !_showMeaning
                          ? Column(
                              key: const ValueKey('word'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  word.wordText,
                                  style:
                                      theme.textTheme.headlineLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                if (word.phonetic != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    word.phonetic!,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      color: theme.colorScheme.secondary,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 24),
                                Text(
                                  '点击卡片显示释义',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              key: const ValueKey('meaning'),
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  word.wordText,
                                  style:
                                      theme.textTheme.headlineMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color:
                                        theme.colorScheme.onPrimaryContainer,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  width: 80,
                                  height: 2,
                                  color: theme.colorScheme.outline,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  word.meaning,
                                  style:
                                      theme.textTheme.titleLarge?.copyWith(
                                    color:
                                        theme.colorScheme.onPrimaryContainer,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                if (word.example != null &&
                                    word.example!.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Text(
                                    word.example!,
                                    style:
                                        theme.textTheme.bodyMedium?.copyWith(
                                      fontStyle: FontStyle.italic,
                                      color: theme
                                          .colorScheme.onPrimaryContainer
                                          .withValues(alpha: 0.8),
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 操作按钮
          if (_showMeaning) ...[
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _markResult(false),
                      icon: const Icon(Icons.close, color: Colors.red),
                      label: const Text('不认识'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: Colors.red),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _markResult(true),
                      icon: const Icon(Icons.check, color: Colors.white),
                      label: const Text('认识了'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: Colors.green,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
