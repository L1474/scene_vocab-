import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../models/glossary_term.dart';
import '../services/database_service.dart';
import '../services/dictionary_service.dart';
import 'word_detail_screen.dart';

/// 术语详情页面 — 三字段：术语名、释义、备注
///
/// 释义中的英文单词可点击跳转到单词详情页
/// 备注支持 Markdown 渲染（**加粗**、`代码`、列表、引用、标题等）
class TermDetailScreen extends StatefulWidget {
  final GlossaryTerm term;

  const TermDetailScreen({super.key, required this.term});

  @override
  State<TermDetailScreen> createState() => _TermDetailScreenState();
}

class _TermDetailScreenState extends State<TermDetailScreen> {
  final _dbService = DatabaseService();
  final _dictService = DictionaryService();
  final _wordController = TextEditingController();
  late GlossaryTerm _term;
  List<String> _relatedWords = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _term = widget.term;
    _loadWords();
  }

  @override
  void dispose() {
    _wordController.dispose();
    super.dispose();
  }

  Future<void> _loadWords() async {
    setState(() => _loading = true);
    final words = await _dbService.getTermWords(widget.term.id!);
    if (mounted) {
      setState(() {
        _relatedWords = words;
        _loading = false;
      });
    }
  }

  Future<void> _editTerm() async {
    final termController = TextEditingController(text: _term.term);
    final defController = TextEditingController(text: _term.definition);
    final notesController = TextEditingController(text: _term.notes ?? '');

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑术语'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: termController,
                decoration: const InputDecoration(
                  labelText: '术语名',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: defController,
                decoration: const InputDecoration(
                  labelText: '释义',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                decoration: const InputDecoration(
                  labelText: '备注（支持 Markdown）',
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, {
              'term': termController.text.trim(),
              'definition': defController.text.trim(),
              'notes': notesController.text.trim(),
            }),
            child: const Text('保存'),
          ),
        ],
      ),
    );

    if (result != null && result['term']!.isNotEmpty) {
      final updated = _term.copyWith(
        term: result['term'],
        definition: result['definition'],
        notes: result['notes']?.isEmpty ?? true ? null : result['notes'],
      );
      await _dbService.updateGlossaryTerm(updated);
      setState(() => _term = updated);
    }
  }

  Future<void> _addRelatedWord() async {
    final text = _wordController.text.trim();
    if (text.isEmpty) return;

    await _dbService.insertTermWord(_term.id!, text);
    _wordController.clear();
    _loadWords();
  }

  /// 备注的 Markdown 渲染样式（等价于 CSS 样式表）
  ///
  /// 在主题默认样式基础上定制：标题层级、行内/块级代码、引用、链接、列表、分割线
  MarkdownStyleSheet _buildMarkdownStyle(ThemeData theme) {
    final codeBg = theme.colorScheme.surfaceContainerHigh;
    return MarkdownStyleSheet.fromTheme(theme).copyWith(
      // 正文与标题层级
      p: theme.textTheme.bodyLarge,
      h1: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
      h2: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
      h3: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      h4: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      // 行内代码：等宽 + 圆角底色胶囊
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: 13,
        color: theme.colorScheme.onSurfaceVariant,
        backgroundColor: codeBg,
      ),
      // 代码块：等宽 + 底色 + 圆角
      codeblockPadding: const EdgeInsets.all(12),
      codeblockDecoration: BoxDecoration(
        color: codeBg,
        borderRadius: BorderRadius.circular(8),
      ),
      // 引用：左侧主题色竖线 + 斜体
      blockquote: theme.textTheme.bodyLarge?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontStyle: FontStyle.italic,
      ),
      blockquotePadding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
      blockquoteDecoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      // 链接与列表
      a: theme.textTheme.bodyLarge?.copyWith(
        color: theme.colorScheme.primary,
        decoration: TextDecoration.underline,
      ),
      listBullet: theme.textTheme.bodyLarge?.copyWith(
        color: theme.colorScheme.primary,
      ),
      // 分割线
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
    );
  }

  /// 从释义文本中提取英文单词并渲染为可点击片段
  List<InlineSpan> _buildDefinitionSpans(String text, ThemeData theme) {
    final spans = <InlineSpan>[];
    // 匹配英文单词（2个字符以上）
    final regex = RegExp(r"\b([a-zA-Z]{2,}(?:[-'][a-zA-Z]+)*)\b");
    int lastEnd = 0;

    for (final match in regex.allMatches(text)) {
      // 添加匹配前的文本
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, match.start)));
      }

      // 添加可点击的单词
      final word = match.group(1)!;
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: GestureDetector(
          onTap: () => _lookupWord(word),
          child: Text(
            word,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: theme.colorScheme.primary.withValues(alpha: 0.5),
            ),
          ),
        ),
      ));

      lastEnd = match.end;
    }

    // 添加剩余文本
    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd)));
    }

    return spans;
  }

  Future<void> _lookupWord(String word) async {
    final result = await _dictService.lookup(word);
    if (mounted) {
      if (result != null) {
        // 弹出悬浮版单词详情
        _showWordPopup(word, result.meaning);
      } else {
        // 直接进入完整版
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => WordDetailScreen(wordText: word, meaning: ''),
          ),
        );
      }
    }
  }

  void _showWordPopup(String word, String meaning) {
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
                word,
                style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(meaning, style: Theme.of(ctx).textTheme.bodyLarge),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                runSpacing: 4,
                children: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              WordDetailScreen(wordText: word, meaning: meaning),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_term.term),
        actions: [
          IconButton(
            onPressed: _editTerm,
            icon: const Icon(Icons.edit),
            tooltip: '编辑',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 术语名
            Center(
              child: Text(
                _term.term,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),

            const SizedBox(height: 24),

            // 释义
            Text('释义', style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            )),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: RichText(
                text: TextSpan(
                  style: theme.textTheme.bodyLarge,
                  children: _buildDefinitionSpans(_term.definition, theme),
                ),
              ),
            ),

            // 备注
            if (_term.notes != null && _term.notes!.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('备注', style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              )),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectionArea(
                  child: MarkdownBody(
                    data: _term.notes!,
                    styleSheet: _buildMarkdownStyle(theme),
                    onTapLink: (text, href, title) {
                      // 备注中可能带链接，点击后提示链接地址（未内置浏览器跳转）
                      final url = (href ?? text).trim();
                      if (url.isNotEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(url),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            ],

            const SizedBox(height: 24),

            // 关联词汇
            Text('关联词汇', style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            )),
            const SizedBox(height: 12),

            // 添加关联词
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _wordController,
                    decoration: const InputDecoration(
                      hintText: '输入关联的单词',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _addRelatedWord(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _addRelatedWord,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),

            const SizedBox(height: 12),

            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_relatedWords.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    '还没有关联词汇',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _relatedWords.map((word) {
                  return Chip(
                    label: Text(word),
                    onDeleted: () async {
                      await _dbService.deleteTermWord(_term.id!, word);
                      _loadWords();
                    },
                  );
                }).toList(),
              ),

            const SizedBox(height: 16),
            Divider(color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 8),
            Text(
              '创建于 ${_term.createdAt}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
