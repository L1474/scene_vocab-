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

/// 词典服务 — 直接查询 stardict.db（77万词，93MB）
///
/// 新词库体积小、速度快，单层直接查询即可满足需求。
class DictionaryService {
  static final DictionaryService _instance = DictionaryService._internal();
  factory DictionaryService() => _instance;
  DictionaryService._internal();

  final StardictService _stardict = StardictService();

  bool _ready = false;
  bool get isReady => _ready;

  /// 初始化：打开 stardict.db
  Future<bool> init() async {
    _ready = await _stardict.init();
    return _ready;
  }

  /// 搜索单词
  Future<List<SearchResult>> search(String query, {int limit = 50}) async {
    if (!_ready) return [];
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

  /// 精确查询
  Future<SearchResult?> lookup(String word) async {
    if (!_ready) return null;
    final entry = await _stardict.lookup(word);
    if (entry == null) return null;
    return SearchResult(
      word: entry.word,
      meaning: entry.bestMeaning,
      phonetic: entry.phonetic,
      collins: entry.collins,
      pos: entry.pos,
      tag: entry.tag,
    );
  }

  /// 批量查询释义
  Future<Map<String, String>> batchLookup(List<String> words) async {
    if (!_ready || words.isEmpty) return {};
    return await _stardict.batchLookup(words);
  }

  /// 完整词典查询 — 返回 DictEntry 全部字段
  Future<DictEntry?> lookupFull(String word) async {
    if (!_ready) return null;
    return await _stardict.lookup(word);
  }
}
