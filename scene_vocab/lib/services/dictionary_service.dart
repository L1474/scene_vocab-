import 'database_service.dart';
import 'stardict_service.dart';

/// 搜索结果
class SearchResult {
  final String word;
  final String meaning;
  final String? phonetic;
  final int? collins;
  final String? pos;
  final String? tag;

  SearchResult({
    required this.word,
    required this.meaning,
    this.phonetic,
    this.collins,
    this.pos,
    this.tag,
  });
}

/// 词典服务 - 两层搜索架构
///
/// 第一层：核心词汇表（Collins 1-5 + 考试 tag，约 2-3 万词）→ 毫秒级
/// 第二层：stardict 完整词典（340 万词）→ 作为兜底
class DictionaryService {
  static final DictionaryService _instance = DictionaryService._internal();
  factory DictionaryService() => _instance;
  DictionaryService._internal();

  final DatabaseService _db = DatabaseService();
  final StardictService _stardict = StardictService();

  bool _useStardict = false;
  bool _coreReady = false;
  int _coreCount = 0;
  bool get useStardict => _useStardict;
  bool get isCoreReady => _coreReady;
  int get coreWordCount => _coreCount;
  int get totalWordCount => _coreReady ? _coreCount : 0;

  /// 初始化
  Future<bool> init() async {
    // 尝试加载 StarDict 完整词典
    _useStardict = await _stardict.init();

    // 尝试加载/构建核心词表
    _coreReady = await _db.isCoreVocabularyPopulated();

    if (!_coreReady && _useStardict) {
      // 首次启动：从 stardict 提取核心词
      await _buildCoreVocabulary();
    }

    if (_coreReady) {
      _coreCount = await _db.getCoreWordCount();
    }

    return _useStardict || _coreReady;
  }

  /// 从 stardict 提取核心词汇到 app 数据库
  Future<void> _buildCoreVocabulary() async {
    try {
      final words = await _stardict.extractCoreVocabulary();
      if (words.isNotEmpty) {
        await _db.bulkInsertCoreWords(words);
        _coreReady = true;
        _coreCount = words.length;
      }
    } catch (_) {
      // 提取失败，后续搜索直接走 stardict
    }
  }

  /// 在核心词表中搜索（快）
  Future<List<SearchResult>> searchCore(String query, {int limit = 50}) async {
    if (!_coreReady) return [];
    final rows = await _db.searchCore(query, limit: limit);
    return rows.map((r) => SearchResult(
      word: r['word']?.toString() ?? '',
      meaning: r['meaning']?.toString() ?? '',
      phonetic: r['phonetic']?.toString(),
      collins: r['collins'] as int?,
      pos: r['pos']?.toString(),
      tag: r['tag']?.toString(),
    )).toList();
  }

  /// 在 stardict 完整词典中搜索（慢，兜底用）
  Future<List<SearchResult>> searchFull(String query, {int limit = 50}) async {
    if (!_useStardict) return [];
    final entries = await _stardict.search(query, limit: limit);
    return entries.map((e) => SearchResult(
      word: e.word,
      meaning: e.bestMeaning,
      phonetic: e.phonetic,
      collins: e.collins,
      pos: e.pos,
      tag: e.tag,
    )).toList();
  }

  /// 自动搜索：先搜核心词，不够再搜完整词典
  Future<({List<SearchResult> results, bool fromCore})> search(String query) async {
    // 优先搜核心词表
    if (_coreReady) {
      final coreResults = await searchCore(query);
      if (coreResults.isNotEmpty) {
        return (results: coreResults, fromCore: true);
      }
    }

    // 核心词搜不到，走完整词典
    if (_useStardict) {
      final fullResults = await searchFull(query);
      return (results: fullResults, fromCore: false);
    }

    return (results: <SearchResult>[], fromCore: true);
  }

  /// 批量查询释义（核心词库一次 + stardict 兜底一次）
  Future<Map<String, String>> batchLookup(List<String> words) async {
    final result = <String, String>{};
    final lowerWords = words.map((w) => w.toLowerCase().trim()).toSet().toList();
    if (lowerWords.isEmpty) return result;

    // 第一层：批量查核心词库（一次 SQL）
    if (_coreReady) {
      final coreResults = await _db.batchLookupCore(lowerWords);
      result.addAll(coreResults);
    }

    // 第二层：查 stardict 补漏
    final misses = lowerWords.where((w) => !result.containsKey(w)).toList();
    if (misses.isNotEmpty && _useStardict) {
      final stardictResults = await _stardict.batchLookup(misses);
      result.addAll(stardictResults);
    }

    return result;
  }

  /// 精确查询
  Future<SearchResult?> lookup(String word) async {
    // 先查核心词表
    if (_coreReady) {
      final row = await _db.lookupCore(word);
      if (row != null) {
        return SearchResult(
          word: row['word']?.toString() ?? '',
          meaning: row['meaning']?.toString() ?? '',
          phonetic: row['phonetic']?.toString(),
          collins: row['collins'] as int?,
          pos: row['pos']?.toString(),
          tag: row['tag']?.toString(),
        );
      }
    }

    // 再查 stardict
    if (_useStardict) {
      final entry = await _stardict.lookup(word);
      if (entry != null) {
        return SearchResult(
          word: entry.word,
          meaning: entry.bestMeaning,
          phonetic: entry.phonetic,
          collins: entry.collins,
          pos: entry.pos,
          tag: entry.tag,
        );
      }
    }

    return null;
  }

  /// 完整词典查询 — 返回 DictEntry 全部字段
  Future<DictEntry?> lookupFull(String word) async {
    if (_useStardict) {
      return await _stardict.lookup(word);
    }
    return null;
  }

  /// 前缀建议
  Future<List<String>> suggest(String prefix) async {
    if (_coreReady) {
      final rows = await _db.prefixCore(prefix, limit: 10);
      return rows.map((r) => r['word']?.toString() ?? '').toList();
    }
    return [];
  }
}
