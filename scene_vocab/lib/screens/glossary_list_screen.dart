import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/scene.dart';
import '../models/glossary_term.dart';
import '../services/database_service.dart';
import '../services/dictionary_service.dart';
import 'term_detail_screen.dart';

/// 术语列表页面 - 场景的术语库
class GlossaryListScreen extends StatefulWidget {
  final Scene scene;

  const GlossaryListScreen({super.key, required this.scene});

  @override
  State<GlossaryListScreen> createState() => _GlossaryListScreenState();
}

class _GlossaryListScreenState extends State<GlossaryListScreen> {
  final _dbService = DatabaseService();
  List<GlossaryTerm> _terms = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadTerms();
  }

  Future<void> _loadTerms() async {
    setState(() => _loading = true);
    final terms = await _dbService.getGlossaryTerms(widget.scene.id!);
    if (mounted) {
      setState(() {
        _terms = terms;
        _loading = false;
      });
    }
  }

  Future<void> _addTerm() async {
    final termController = TextEditingController();
    final defController = TextEditingController();
    final notesController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加术语'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: termController,
                decoration: const InputDecoration(
                  labelText: '术语名',
                  hintText: '例如：RAG',
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: defController,
                decoration: const InputDecoration(
                  labelText: '释义',
                  hintText: '例如：Retrieval-Augmented Generation',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                decoration: const InputDecoration(
                  labelText: '备注（可选）',
                  hintText: '支持 Markdown：**加粗**、`代码`、列表、引用…',
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('添加'),
          ),
        ],
      ),
    );

    if (result == true && termController.text.trim().isNotEmpty) {
      final term = GlossaryTerm(
        sceneId: widget.scene.id!,
        term: termController.text.trim(),
        definition: defController.text.trim(),
        notes: notesController.text.trim().isEmpty
            ? null
            : notesController.text.trim(),
        createdAt: DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now()),
      );
      await _dbService.insertGlossaryTerm(term);
      _loadTerms();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_terms.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bookmark_outline,
                size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text('还没有术语条目', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _addTerm,
              icon: const Icon(Icons.add),
              label: const Text('添加术语'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadTerms,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _terms.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton.icon(
                onPressed: _addTerm,
                icon: const Icon(Icons.add),
                label: const Text('添加术语'),
              ),
            );
          }

          final term = _terms[index - 1];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TermDetailScreen(term: term),
                  ),
                );
                _loadTerms();
              },
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.tertiaryContainer,
                child: Text(
                  term.term.isNotEmpty ? term.term[0].toUpperCase() : '?',
                  style: TextStyle(
                    color: theme.colorScheme.onTertiaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              title: Text(term.term,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(term.definition,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('删除术语'),
                      content: Text('确定要删除 "${term.term}" 吗？'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                Theme.of(ctx).colorScheme.error,
                          ),
                          child: const Text('删除'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true && term.id != null) {
                    await _dbService.deleteGlossaryTerm(term.id!);
                    _loadTerms();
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
