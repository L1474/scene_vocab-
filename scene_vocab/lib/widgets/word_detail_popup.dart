import 'package:flutter/material.dart';
import '../models/word.dart';
import '../models/word_book.dart';
import '../services/database_service.dart';
import '../services/tts_service.dart';
import '../screens/word_detail_screen.dart';

/// 单词详情弹窗组件（悬浮版）
///
/// 显示单词和释义，提供：
/// - 加入单词本按钮（可选择目标单词本）
/// - 跳转到单词详情页完整版的入口
///
/// 触发场景：
/// - 卡片详情页 → 点击图片上的取词框
/// - 术语详情页 → 点击释义中的单词
class WordDetailPopup extends StatelessWidget {
  final String wordText;
  final String meaning;
  final String? phonetic;
  final String? example;
  final int? wordId;

  const WordDetailPopup({
    super.key,
    required this.wordText,
    required this.meaning,
    this.phonetic,
    this.example,
    this.wordId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ttsService = TtsService();

    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题行
            Row(
              children: [
                Expanded(
                  child: Text(
                    wordText,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => ttsService.speak(wordText),
                  icon: const Icon(Icons.volume_up),
                  tooltip: '发音',
                ),
              ],
            ),

            // 音标
            if (phonetic != null && phonetic!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  phonetic!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.secondary,
                  ),
                ),
              ),

            // 释义
            const Divider(),
            Text(
              '释义',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(meaning.isNotEmpty ? meaning : '(暂无释义)',
                style: theme.textTheme.bodyLarge),

            // 例句
            if (example != null && example!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                '例句',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(example!, style: theme.textTheme.bodyMedium),
            ],

            const SizedBox(height: 16),

            // 操作按钮
            Wrap(
              alignment: WrapAlignment.end,
              runSpacing: 4,
              children: [
                // 加入单词本
                TextButton.icon(
                  onPressed: () => _addToWordBook(context),
                  icon: const Icon(Icons.playlist_add, size: 18),
                  label: const Text('加入单词本'),
                ),
                const SizedBox(width: 4),
                // 查看完整详情
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => WordDetailScreen(
                          wordText: wordText,
                          meaning: meaning,
                          wordId: wordId,
                        ),
                      ),
                    );
                  },
                  child: const Text('查看详情'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('关闭'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addToWordBook(BuildContext context) async {
    final dbService = DatabaseService();

    // 获取所有可用单词本
    List<WordBook> books = [];
    try {
      final scenes = await dbService.getScenes();
      for (final scene in scenes) {
        if (scene.id != null) {
          final sceneBooks = await dbService.getWordBooks(scene.id!);
          books.addAll(sceneBooks);
        }
      }
    } catch (_) {}

    if (!context.mounted) return;

    if (books.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在场景的「单词本」标签中创建单词本')),
      );
      return;
    }

    // 选择单词本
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

    if (selectedBookId == null || !context.mounted) return;

    // 确保有 Word 实体
    int? wId = wordId;
    if (wId == null) {
      final existing = await dbService.findWordByText(wordText);
      if (existing != null) {
        wId = existing.id;
      } else {
        final word = Word(
          wordText: wordText,
          meaning: meaning,
          phonetic: phonetic,
          example: example,
          createdAt: DateTime.now().toIso8601String(),
        );
        wId = await dbService.insertWord(word);
      }
    }

    if (wId != null) {
      await dbService.addWordToBook(selectedBookId, wId);
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"$wordText" 已加入单词本')),
        );
      }
    }
  }

  /// 便捷方法：显示单词详情弹窗
  static Future<void> show(BuildContext context, {
    required String wordText,
    required String meaning,
    String? phonetic,
    String? example,
    int? wordId,
  }) {
    return showDialog(
      context: context,
      builder: (_) => WordDetailPopup(
        wordText: wordText,
        meaning: meaning,
        phonetic: phonetic,
        example: example,
        wordId: wordId,
      ),
    );
  }
}
