import 'dart:async';
import 'package:flutter/material.dart';
import '../models/word.dart';
import '../models/word_book.dart';
import '../services/database_service.dart';
import '../services/dictionary_service.dart';
import '../services/tts_service.dart';
import 'word_detail_screen.dart';

/// 单词查询页面 — 实时搜索 + 点击进详情 + 直接加入单词本
class WordLookupScreen extends StatefulWidget {
  const WordLookupScreen({super.key});

  @override
  State<WordLookupScreen> createState() => _WordLookupScreenState();
}

class _WordLookupScreenState extends State<WordLookupScreen> {
  final _dict = DictionaryService();
  final _tts = TtsService();
  final _db = DatabaseService();
  final _controller = TextEditingController();

  List<SearchResult> _results = [];
  bool _searching = false;
  bool _fromCore = true;
  Timer? _debounce;

  @override
  void dispose() {
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    if (text.trim().length < 2) {
      setState(() => _results = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () => _doSearch());
  }

  Future<void> _doSearch() async {
    final query = _controller.text.trim();
    if (query.length < 2) return;

    setState(() => _searching = true);

    final result = await _dict.search(query);

    if (mounted) {
      setState(() {
        _results = result.results;
        _fromCore = result.fromCore;
        _searching = false;
      });
    }
  }

  Future<void> _searchFull() async {
    final query = _controller.text.trim();
    if (query.isEmpty) return;

    setState(() => _searching = true);

    final results = await _dict.searchFull(query);

    if (mounted) {
      setState(() {
        _results = results;
        _fromCore = false;
        _searching = false;
      });
    }
  }

  void _speak(String word) {
    _tts.speak(word);
    if (!_tts.hasEnglish) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('未检测到英文语音引擎，请在系统设置中安装'),
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  void _openDetail(SearchResult r) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WordDetailScreen(
        wordText: r.word,
        meaning: r.meaning,
      ),
    ));
  }

  Future<void> _addToWordbook(SearchResult r) async {
    // 获取所有可用单词本
    List<WordBook> books = [];
    try {
      final scenes = await _db.getScenes();
      for (final scene in scenes) {
        if (scene.id != null) {
          final sceneBooks = await _db.getWordBooks(scene.id!);
          books.addAll(sceneBooks);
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

    // 选单词本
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

    // 确保 Word 实体存在
    int? wordId;
    final existing = await _db.findWordByText(r.word);
    if (existing != null) {
      wordId = existing.id;
    } else {
      final word = Word(
        wordText: r.word,
        meaning: r.meaning,
        phonetic: r.phonetic,
        pos: r.pos,
        collins: r.collins,
        tag: r.tag,
        createdAt: DateTime.now().toIso8601String(),
      );
      wordId = await _db.insertWord(word);
    }

    if (wordId != null) {
      await _db.addWordToBook(selectedBookId, wordId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${r.word}" 已加入单词本')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasResults = _results.isNotEmpty;
    final query = _controller.text.trim();

    return Scaffold(
      appBar: AppBar(title: const Text('查词')),
      body: Column(
        children: [
          // 搜索栏
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '输入英文单词...',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _controller.clear();
                              setState(() => _results = []);
                            },
                          )
                        : null,
              ),
              onChanged: _onChanged,
            ),
          ),

          // 完整词典兜底按钮
          if (hasResults && _fromCore && _dict.useStardict && _results.length < 5)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _searchFull,
                  icon: const Icon(Icons.manage_search, size: 18),
                  label: Text('在 340 万完整词典中搜索 "$query"'),
                ),
              ),
            ),

          const Divider(height: 1),

          // 结果列表
          Expanded(
            child: _searching
                ? const Center(child: CircularProgressIndicator())
                : hasResults
                    ? ListView.separated(
                        itemCount: _results.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1, indent: 16, endIndent: 16),
                        itemBuilder: (context, index) {
                          final r = _results[index];
                          return _ResultRow(
                            word: r.word,
                            meaning: r.meaning,
                            onSpeak: () => _speak(r.word),
                            onTap: () => _openDetail(r),
                            onAddToBook: () => _addToWordbook(r),
                          );
                        },
                      )
                    : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// 单行结果：单词 + 释义 + 发音 + 加入单词本
class _ResultRow extends StatelessWidget {
  final String word;
  final String meaning;
  final VoidCallback onSpeak;
  final VoidCallback onTap;
  final VoidCallback onAddToBook;

  const _ResultRow({
    required this.word,
    required this.meaning,
    required this.onSpeak,
    required this.onTap,
    required this.onAddToBook,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    word,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meaning.isNotEmpty ? meaning : '(无释义)',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onAddToBook,
              icon: const Icon(Icons.playlist_add),
              tooltip: '加入单词本',
              color: theme.colorScheme.primary,
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              onPressed: onSpeak,
              icon: const Icon(Icons.volume_up),
              tooltip: '发音',
              color: theme.colorScheme.primary,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}
