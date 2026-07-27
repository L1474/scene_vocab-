import 'package:flutter/material.dart';
import '../models/word.dart';
import '../models/word_book.dart';
import '../services/database_service.dart';
import '../services/dictionary_service.dart';
import '../services/stardict_service.dart';
import '../services/tts_service.dart';
import '../services/word_data_parser.dart';

/// 单词详情页 — 类有道词典，按类别分区展示
///
/// 将 ECDICT 的扁平字段解析为结构化数据后分类展示：
/// 英文释义 / 中文翻译 / 词形变化 / 同根词 / 词频信息
class WordDetailScreen extends StatefulWidget {
  final String wordText;
  final String meaning;
  final int? wordId;

  const WordDetailScreen({
    super.key,
    required this.wordText,
    required this.meaning,
    this.wordId,
  });

  @override
  State<WordDetailScreen> createState() => _WordDetailScreenState();
}

class _WordDetailScreenState extends State<WordDetailScreen> {
  final _dbService = DatabaseService();
  final _dictService = DictionaryService();
  final _ttsService = TtsService();

  DictEntry? _entry;
  List<WordBook> _wordBooks = [];
  bool _loading = true;

  // 解析后的结构化数据
  List<DefinitionEntry> _definitions = [];
  List<TranslationGroup> _translations = [];
  ExchangeData? _exchangeData;
  List<String> _wordFamily = [];

  @override
  void initState() {
    super.initState();
    _loadWord();
  }

  Future<void> _loadWord() async {
    setState(() => _loading = true);

    // 查完整词典
    final entry = await _dictService.lookupFull(widget.wordText);

    // 解析结构化数据
    List<DefinitionEntry> defs = [];
    List<TranslationGroup> trans = [];
    ExchangeData? exch;
    List<String> family = [];

    if (entry != null) {
      defs = WordDataParser.parseDefinitions(entry.definition);
      trans = WordDataParser.parseTranslations(entry.translation);
      exch = WordDataParser.parseExchange(entry.exchange);
      family = WordDataParser.deriveWordFamily(entry.word, entry.exchange);
    }

    // 获取单词本列表
    List<WordBook> books = [];
    try {
      final scenes = await _dbService.getScenes();
      for (final s in scenes) {
        if (s.id != null) {
          final b = await _dbService.getWordBooks(s.id!);
          books.addAll(b);
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _entry = entry;
        _definitions = defs;
        _translations = trans;
        _exchangeData = exch;
        _wordFamily = family;
        _wordBooks = books;
        _loading = false;
      });
    }
  }

  Future<void> _addToWordBook() async {
    if (_wordBooks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在场景中创建单词本')),
      );
      return;
    }

    int? wordId = widget.wordId;
    if (wordId == null) {
      final existing = await _dbService.findWordByText(widget.wordText);
      if (existing != null) {
        wordId = existing.id;
      } else {
        final newWord = Word(
          wordText: widget.wordText,
          meaning: _entry?.bestMeaning ?? widget.meaning,
          phonetic: _entry?.phonetic,
          pos: _entry?.pos,
          collins: _entry?.collins,
          oxford: _entry?.oxford,
          tag: _entry?.tag,
          bnc: _entry?.bnc,
          frq: _entry?.frq,
          exchange: _entry?.exchange,
          createdAt: DateTime.now().toIso8601String(),
        );
        wordId = await _dbService.insertWord(newWord);
      }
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
          SnackBar(content: Text('"${widget.wordText}" 已加入单词本')),
        );
      }
    }
  }

  void _navigateToWord(String word) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WordDetailScreen(
        wordText: word,
        meaning: '',
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.wordText)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final entry = _entry;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.wordText),
        actions: [
          IconButton(
            onPressed: () => _ttsService.speak(widget.wordText),
            icon: const Icon(Icons.volume_up),
            tooltip: '发音',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ===== 词条头部 =====
            _WordHeader(
              word: widget.wordText,
              phonetic: entry?.phonetic,
              collins: entry?.collins,
              pos: entry?.pos,
              onSpeak: () => _ttsService.speak(widget.wordText),
            ),

            if (entry == null) ...[
              // 词库未收录
              const SizedBox(height: 24),
              _SectionCard(
                title: '释义',
                icon: Icons.translate,
                child: Text(
                  widget.meaning.isNotEmpty ? widget.meaning : '(暂无释义)',
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            ] else ...[
              const SizedBox(height: 16),

              // ===== 考试标签 =====
              if (entry.tag != null && entry.tag!.isNotEmpty)
                _TagsRow(tag: entry.tag!),

              // ===== 英文释义 =====
              if (_definitions.isNotEmpty)
                _DefinitionListSection(definitions: _definitions),

              // ===== 中文翻译 =====
              if (_translations.isNotEmpty)
                _TranslationSection(groups: _translations),

              // ===== 词形变化 =====
              if (_exchangeData != null && _exchangeData!.hasAny)
                _ExchangeCard(data: _exchangeData!),

              // ===== 同根词 =====
              if (_wordFamily.length > 1)
                _WordFamilySection(
                  family: _wordFamily,
                  onWordTap: _navigateToWord,
                ),

              // ===== 词频信息 =====
              if (entry.collins != null ||
                  entry.bnc != null ||
                  entry.frq != null ||
                  entry.oxford != null)
                _FrequencyCard(entry: entry),
            ],

            const SizedBox(height: 16),

            // ===== 加入单词本 =====
            Center(
              child: OutlinedButton.icon(
                onPressed: _addToWordBook,
                icon: const Icon(Icons.playlist_add),
                label: const Text('加入单词本'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

// ==================== 子组件 ====================

/// 词条头部 — 单词 + 音标 + Collins 星级 + 词性
class _WordHeader extends StatelessWidget {
  final String word;
  final String? phonetic;
  final int? collins;
  final String? pos;
  final VoidCallback onSpeak;

  const _WordHeader({
    required this.word,
    this.phonetic,
    this.collins,
    this.pos,
    required this.onSpeak,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final posList = WordDataParser.parsePosList(pos);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // 单词
            Text(
              word,
              style: theme.textTheme.headlineLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),

            // 音标
            if (phonetic != null && phonetic!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                phonetic!,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
              ),
            ],

            const SizedBox(height: 12),

            // 词性标签
            if (posList.isNotEmpty)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: posList.map((p) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    p.frequency != null
                        ? '${p.label} ${p.frequency}%'
                        : p.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                )).toList(),
              ),

            // Collins 星级
            if (collins != null && collins! > 0) ...[
              const SizedBox(height: 8),
              _CollinsStars(stars: collins!),
            ],

            const SizedBox(height: 12),

            // 发音按钮
            FilledButton.icon(
              onPressed: onSpeak,
              icon: const Icon(Icons.volume_up, size: 18),
              label: const Text('发音'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Collins 星级显示
class _CollinsStars extends StatelessWidget {
  final int stars;

  const _CollinsStars({required this.stars});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayStars = stars.clamp(0, 5);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Collins ', style: theme.textTheme.labelSmall),
        ...List.generate(5, (i) {
          return Icon(
            i < displayStars ? Icons.star : Icons.star_border,
            size: 16,
            color: i < displayStars ? Colors.amber : theme.colorScheme.outline,
          );
        }),
      ],
    );
  }
}

/// 考试标签行
class _TagsRow extends StatelessWidget {
  final String tag;

  const _TagsRow({required this.tag});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tags = tag.split(' ').where((t) => t.trim().isNotEmpty).toList();

    if (tags.isEmpty) return const SizedBox.shrink();

    final colorMap = {
      'cet4': Colors.blue,
      'cet6': Colors.indigo,
      'ky': Colors.deepPurple,
      'ielts': Colors.teal,
      'toefl': Colors.orange,
      'gre': Colors.red,
      'sat': Colors.brown,
      'gaokao': Colors.pink,
      'zk': Colors.green,
      'gk': Colors.lightGreen,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: tags.map((t) {
          final lower = t.toLowerCase();
          final color = colorMap[lower] ?? theme.colorScheme.primary;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Text(
              t.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// 英文释义列表
class _DefinitionListSection extends StatelessWidget {
  final List<DefinitionEntry> definitions;

  const _DefinitionListSection({required this.definitions});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // 按词性分组
    final grouped = <String, List<DefinitionEntry>>{};
    for (final d in definitions) {
      final key = d.pos ?? '其他';
      grouped.putIfAbsent(key, () => []);
      grouped[key]!.add(d);
    }

    return _SectionCard(
      title: '英文释义',
      icon: Icons.menu_book,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: grouped.entries.map((entry) {
          final pos = entry.key;
          final items = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (pos != '其他')
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      pos,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ...items.asMap().entries.map((e) => Padding(
                  padding: const EdgeInsets.only(top: 4, left: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (items.length > 1)
                        Text(
                          '${e.key + 1}. ',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          e.value.text,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// 中文翻译区域 — 按词性+领域分组
class _TranslationSection extends StatelessWidget {
  final List<TranslationGroup> groups;

  const _TranslationSection({required this.groups});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return _SectionCard(
      title: '中文翻译',
      icon: Icons.translate,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: groups.map((g) {
          final hasLabel = g.pos != null || g.domain != null;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasLabel)
                  SizedBox(
                    width: 56,
                    child: Text(
                      g.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Expanded(
                  child: Text(
                    g.items.join('；'),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// 词形变化卡片
class _ExchangeCard extends StatelessWidget {
  final ExchangeData data;

  const _ExchangeCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = WordDataParser.getExchangeList(data);

    if (items.isEmpty) return const SizedBox.shrink();

    return _SectionCard(
      title: '词形变化',
      icon: Icons.transform,
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: items.map((e) => Chip(
          avatar: Text(
            e.value,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          label: Text(e.label, style: theme.textTheme.labelSmall),
          visualDensity: VisualDensity.compact,
        )).toList(),
      ),
    );
  }
}

/// 同根词区域
class _WordFamilySection extends StatelessWidget {
  final List<String> family;
  final void Function(String word) onWordTap;

  const _WordFamilySection({
    required this.family,
    required this.onWordTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return _SectionCard(
      title: '同根词',
      icon: Icons.account_tree,
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: family.map((w) => ActionChip(
          label: Text(w, style: theme.textTheme.labelMedium),
          onPressed: () => onWordTap(w),
          visualDensity: VisualDensity.compact,
        )).toList(),
      ),
    );
  }
}

/// 词频信息卡片
class _FrequencyCard extends StatelessWidget {
  final DictEntry entry;

  const _FrequencyCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: '词频信息',
      icon: Icons.bar_chart,
      child: Column(
        children: [
          if (entry.collins != null && entry.collins! > 0)
            _FreqRowStars(entry.collins!),
          if (entry.bnc != null && entry.bnc! > 0)
            _FreqRow('BNC 词频', '#${entry.bnc}'),
          if (entry.frq != null && entry.frq! > 0)
            _FreqRow('COCA 词频', '#${entry.frq}'),
          if (entry.oxford != null && entry.oxford! > 0)
            _FreqRowOxford(),
        ].expand((w) => [w, const SizedBox(height: 4)]).toList(),
      ),
    );
  }
}

class _FreqRow extends StatelessWidget {
  final String label;
  final String value;

  const _FreqRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        Text(value,
            style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary)),
      ],
    );
  }
}

class _FreqRowStars extends StatelessWidget {
  final int stars;

  const _FreqRowStars(this.stars);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('Collins 星级', style: theme.textTheme.bodySmall),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ...List.generate(stars.clamp(0, 5), (_) => Icon(
                  Icons.star, size: 16, color: Colors.amber)),
            const SizedBox(width: 4),
            Text('($stars/5)',
                style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary)),
          ],
        ),
      ],
    );
  }
}

class _FreqRowOxford extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('Oxford 3000', style: theme.textTheme.bodySmall),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, size: 16, color: Colors.green),
            const SizedBox(width: 4),
            Text('核心词',
                style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary)),
          ],
        ),
      ],
    );
  }
}

/// 通用区块卡片
class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
