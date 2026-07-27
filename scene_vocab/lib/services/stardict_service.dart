import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path_provider/path_provider.dart';

/// StarDict 词典条目
class DictEntry {
  final int id;
  final String word;
  final String? sw; // simplified word
  final String? phonetic;
  final String? definition;
  final String? translation;
  final String? pos; // part of speech
  final int? collins; // Collins 星级 (1-5)
  final int? oxford; // Oxford 频率
  final String? tag;
  final int? bnc; // BNC 词频
  final int? frq; // COCA 词频
  final String? exchange; // 词形变化
  final String? detail;
  final String? audio;

  DictEntry({
    required this.id,
    required this.word,
    this.sw,
    this.phonetic,
    this.definition,
    this.translation,
    this.pos,
    this.collins,
    this.oxford,
    this.tag,
    this.bnc,
    this.frq,
    this.exchange,
    this.detail,
    this.audio,
  });

  factory DictEntry.fromMap(Map<String, dynamic> map) {
    return DictEntry(
      id: map['id'] as int,
      word: map['word']?.toString() ?? '',
      sw: map['sw']?.toString(),
      phonetic: map['phonetic']?.toString(),
      definition: map['definition']?.toString(),
      translation: map['translation']?.toString(),
      pos: map['pos']?.toString(),
      collins: map['collins'] as int?,
      oxford: map['oxford'] as int?,
      tag: map['tag']?.toString(),
      bnc: map['bnc'] as int?,
      frq: map['frq'] as int?,
      exchange: map['exchange']?.toString(),
      detail: map['detail']?.toString(),
      audio: map['audio']?.toString(),
    );
  }

  /// 精简的释义（优先用 translation，否则用 definition）
  String get bestMeaning {
    if (translation != null && translation!.isNotEmpty) return translation!;
    if (definition != null && definition!.isNotEmpty) return definition!;
    return '无释义';
  }

  /// 是否有高质量数据
  bool get isHighQuality => collins != null || oxford != null || bnc != null;

  @override
  String toString() => '$word: $bestMeaning';
}

/// StarDict 词典服务 - 从 stardict.db 查询单词
///
/// 数据库包含 340万+ 英汉词条，使用 SQLite 查询。
/// 需要在设备上放置 stardict.db 文件。
class StardictService {
  static final StardictService _instance = StardictService._internal();
  factory StardictService() => _instance;
  StardictService._internal();

  Database? _db;
  bool _initialized = false;

  /// DB 可能存放的路径列表（按优先级）
  static const _searchPaths = [
    '/sdcard/stardict.db',           // 外部存储根目录
    '/sdcard/Download/stardict.db',   // 下载目录
    '/data/local/tmp/stardict.db',    // adb push 常用位置
  ];

  /// 是否已初始化
  bool get isReady => _initialized;

  /// 初始化：查找并打开 stardict.db
  Future<bool> init() async {
    if (_initialized) return true;

    // 动态构建搜索路径（app 内部目录优先）
    final searchPaths = <String>[];
    try {
      final appDir = await getApplicationDocumentsDirectory();
      searchPaths.add('${appDir.path}/stardict.db');         // 优先：app 文档目录
      searchPaths.add('${appDir.parent.path}/files/stardict.db'); // app 内部 files 目录
    } catch (_) {}
    searchPaths.addAll(_searchPaths);                         // 追加：外部路径

    String? dbPath;
    for (final path in searchPaths) {
      final file = File(path);
      if (await file.exists()) {
        dbPath = path;
        break;
      }
    }

    if (dbPath == null) {
      return false; // 没找到数据库文件
    }

    try {
      _db = await openDatabase(
        dbPath,
        readOnly: true,
      );
      _initialized = true;
      return true;
    } catch (e) {
      _db = null;
      return false;
    }
  }

  /// 精确查询单词
  Future<DictEntry?> lookup(String word) async {
    if (!_initialized || _db == null) return null;

    final cleanWord = word.toLowerCase().trim();

    // 先精确匹配
    var results = await _db!.query(
      'stardict',
      where: 'LOWER(word) = ?',
      whereArgs: [cleanWord],
      limit: 1,
    );

    if (results.isEmpty) {
      // 再尝试 sw (simplified word) 匹配
      results = await _db!.query(
        'stardict',
        where: 'LOWER(sw) = ?',
        whereArgs: [cleanWord],
        limit: 1,
      );
    }

    if (results.isEmpty) return null;
    return DictEntry.fromMap(results.first);
  }

  /// 前缀搜索（用于自动补全）
  Future<List<DictEntry>> prefixSearch(String prefix, {int limit = 20}) async {
    if (!_initialized || _db == null) return [];

    final cleanPrefix = prefix.toLowerCase().trim();
    if (cleanPrefix.isEmpty) return [];

    final results = await _db!.query(
      'stardict',
      where: 'LOWER(sw) LIKE ?',
      whereArgs: ['$cleanPrefix%'],
      orderBy: 'collins DESC, bnc DESC',
      limit: limit,
    );

    return results.map((m) => DictEntry.fromMap(m)).toList();
  }

  /// 模糊搜索（在 word 和 translation 中搜索）
  Future<List<DictEntry>> search(String query, {int limit = 50}) async {
    if (!_initialized || _db == null) return [];

    final cleanQuery = query.toLowerCase().trim();
    if (cleanQuery.isEmpty) return [];

    // LIKE 搜索
    final results = await _db!.query(
      'stardict',
      where: 'LOWER(word) LIKE ? OR LOWER(translation) LIKE ?',
      whereArgs: ['%$cleanQuery%', '%$cleanQuery%'],
      orderBy: 'collins DESC, bnc DESC, frq DESC',
      limit: limit,
    );

    return results.map((m) => DictEntry.fromMap(m)).toList();
  }

  /// 获取常用词（按词频排序）
  Future<List<DictEntry>> getCommonWords({int limit = 100, int offset = 0}) async {
    if (!_initialized || _db == null) return [];

    final results = await _db!.query(
      'stardict',
      where: 'collins IS NOT NULL OR bnc IS NOT NULL',
      orderBy: 'collins DESC, bnc DESC',
      limit: limit,
      offset: offset,
    );

    return results.map((m) => DictEntry.fromMap(m)).toList();
  }

  /// 批量精确查询
  Future<Map<String, String>> batchLookup(List<String> words) async {
    final result = <String, String>{};
    if (!_initialized || _db == null || words.isEmpty) return result;

    final lowerWords = words.map((w) => w.toLowerCase().trim()).toList();
    final placeholders = lowerWords.map((_) => '?').join(',');
    final args = [...lowerWords, ...lowerWords];

    final rows = await _db!.rawQuery(
      'SELECT word, translation, definition FROM stardict '
      'WHERE LOWER(word) IN ($placeholders) OR LOWER(sw) IN ($placeholders)',
      args,
    );

    for (final row in rows) {
      final word = (row['word']?.toString() ?? '').toLowerCase();
      final meaning = row['translation']?.toString() ??
                      row['definition']?.toString() ??
                      '';
      if (meaning.isNotEmpty && !result.containsKey(word)) {
        result[word] = meaning;
      }
    }
    return result;
  }

  /// 获取总词条数
  Future<int> getEntryCount() async {
    if (!_initialized || _db == null) return 0;
    final result = await _db!.rawQuery('SELECT COUNT(*) as cnt FROM stardict');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// 提取核心词汇（Collins 1-5 星 或 有考试 tag）
  /// 返回 List<Map>，供 DatabaseService 导入
  Future<List<Map<String, dynamic>>> extractCoreVocabulary({int batchSize = 5000}) async {
    if (!_initialized || _db == null) return [];

    final all = <Map<String, dynamic>>[];
    int offset = 0;

    while (true) {
      final batch = await _db!.query(
        'stardict',
        columns: ['word', 'sw', 'phonetic', 'translation', 'definition', 'pos', 'collins', 'oxford', 'tag', 'bnc', 'frq', 'exchange'],
        where: 'collins >= 1 OR tag IS NOT NULL AND tag != \'\'',
        orderBy: 'collins DESC, bnc ASC',
        limit: batchSize,
        offset: offset,
      );

      if (batch.isEmpty) break;

      for (final row in batch) {
        all.add({
          'word': row['word'],
          'sw': row['sw'],
          'phonetic': row['phonetic'],
          'meaning': (row['translation'] ?? row['definition'] ?? '').toString(),
          'pos': row['pos'],
          'collins': row['collins'],
          'oxford': row['oxford'],
          'tag': row['tag'],
          'bnc': row['bnc'],
          'frq': row['frq'],
          'exchange': row['exchange'],
        });
      }

      offset += batchSize;
      // 最多提取 5 万条（安全上限）
      if (offset >= 50000) break;
    }

    return all;
  }

  /// 数据库文件路径（公开，供外部读取）
  String? get dbPath => _db?.path;

  /// 关闭数据库
  Future<void> close() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
    _initialized = false;
  }
}
