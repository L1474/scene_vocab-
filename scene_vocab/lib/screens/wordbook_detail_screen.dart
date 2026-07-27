import 'package:flutter/material.dart';
import '../models/word.dart';
import '../models/word_book.dart';
import '../services/database_service.dart';
import '../services/tts_service.dart';
import 'word_detail_screen.dart';
import 'review_screen.dart';

/// 单词本详情页 — 展示单词本内所有单词
class WordBookDetailScreen extends StatefulWidget {
  final WordBook book;

  const WordBookDetailScreen({super.key, required this.book});

  @override
  State<WordBookDetailScreen> createState() => _WordBookDetailScreenState();
}

class _WordBookDetailScreenState extends State<WordBookDetailScreen> {
  final _dbService = DatabaseService();
  final _ttsService = TtsService();
  List<Word> _words = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadWords();
  }

  Future<void> _loadWords() async {
    setState(() => _loading = true);
    final words = await _dbService.getWordsInBook(widget.book.id!);
    if (mounted) {
      setState(() {
        _words = words;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.name),
        actions: [
          if (_words.isNotEmpty)
            IconButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReviewScreen(
                      sceneId: widget.book.sceneId,
                      sceneName: widget.book.name,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.quiz),
              tooltip: '复习',
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _words.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.text_fields,
                          size: 48, color: theme.colorScheme.outline),
                      const SizedBox(height: 16),
                      Text('单词本为空', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text(
                        '在卡片详情页中将单词加入此单词本',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _words.length,
                  itemBuilder: (context, index) {
                    final word = _words[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => WordDetailScreen(
                                wordText: word.wordText,
                                meaning: word.meaning,
                                wordId: word.id,
                              ),
                            ),
                          );
                          _loadWords();
                        },
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Text(
                            word.wordText.isNotEmpty
                                ? word.wordText[0].toUpperCase()
                                : '?',
                            style: TextStyle(
                              color: theme.colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          word.wordText,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          word.meaning,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: () => _ttsService.speak(word.wordText),
                              icon: const Icon(Icons.volume_up),
                              tooltip: '发音',
                            ),
                            IconButton(
                              onPressed: () async {
                                await _dbService.removeWordFromBook(
                                    widget.book.id!, word.id!);
                                _loadWords();
                              },
                              icon: const Icon(Icons.remove_circle_outline),
                              tooltip: '移出单词本',
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
