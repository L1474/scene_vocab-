import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/scene.dart';
import '../models/word_book.dart';
import '../services/database_service.dart';
import 'wordbook_detail_screen.dart';

/// 单词本列表页面 — 场景内所有单词本
class WordBookListScreen extends StatefulWidget {
  final Scene scene;

  const WordBookListScreen({super.key, required this.scene});

  @override
  State<WordBookListScreen> createState() => _WordBookListScreenState();
}

class _WordBookListScreenState extends State<WordBookListScreen> {
  final _dbService = DatabaseService();
  List<WordBook> _books = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  Future<void> _loadBooks() async {
    setState(() => _loading = true);
    final books = await _dbService.getWordBooks(widget.scene.id!);
    if (mounted) {
      setState(() {
        _books = books;
        _loading = false;
      });
    }
  }

  Future<void> _createBook() async {
    final nameController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建单词本'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: '单词本名称',
            hintText: '例如：核心词汇、生词本',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('创建'),
          ),
        ],
      ),
    );

    if (result == true && nameController.text.trim().isNotEmpty) {
      final book = WordBook(
        sceneId: widget.scene.id!,
        name: nameController.text.trim(),
        createdAt: DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now()),
      );
      await _dbService.insertWordBook(book);
      _loadBooks();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_books.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.menu_book_outlined,
                size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text('还没有单词本', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              '创建单词本来整理卡片中收集的单词',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _createBook,
              icon: const Icon(Icons.add),
              label: const Text('新建单词本'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadBooks,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _books.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton.icon(
                onPressed: _createBook,
                icon: const Icon(Icons.add),
                label: const Text('新建单词本'),
              ),
            );
          }

          final book = _books[index - 1];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => WordBookDetailScreen(book: book),
                  ),
                );
                _loadBooks();
              },
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.secondaryContainer,
                child: Icon(
                  Icons.menu_book,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
              title: Text(book.name,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('创建于 ${book.createdAt}'),
              trailing: IconButton(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('删除单词本'),
                      content: Text('确定要删除 "${book.name}" 吗？'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(ctx).colorScheme.error,
                          ),
                          child: const Text('删除'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true && book.id != null) {
                    await _dbService.deleteWordBook(book.id!);
                    _loadBooks();
                  }
                },
                icon: const Icon(Icons.delete_outline),
                tooltip: '删除',
              ),
            ),
          );
        },
      ),
    );
  }
}
