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
/// 数据库包含 77万+ 英汉词条，使用 SQLite 查询。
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

    final q = word.toLowerCase().trim();
    if (q.isEmpty) return null;

    // 精确匹配（LIKE 不区分大小写，能利用索引）
    final results = await _db!.query(
      'stardict',
      where: 'word LIKE ? OR sw LIKE ?',
      whereArgs: [q, q],
      orderBy: 'CASE WHEN LOWER(word) = ? THEN 0 ELSE 1 END',
      limit: 1,
    );

    if (results.isEmpty) return null;
    return DictEntry.fromMap(results.first);
  }

  /// 前缀搜索（用于自动补全）
  Future<List<DictEntry>> prefixSearch(String prefix, {int limit = 20}) async {
    if (!_initialized || _db == null) return [];

    final q = prefix.toLowerCase().trim();
    if (q.isEmpty) return [];

    final results = await _db!.rawQuery(
      'SELECT * FROM stardict WHERE word LIKE ? || \'%\' '
      'ORDER BY LENGTH(word) ASC, collins DESC '
      'LIMIT ?',
      [q, limit],
    );

    return results.map((m) => DictEntry.fromMap(m)).toList();
  }

  /// 检测是否包含中文字符
  static bool _isChinese(String s) => RegExp(r'[一-鿿]').hasMatch(s);

  /// 搜索 — 英文前缀匹配 / 中文查释义
  /// "hur" → "hurt", "hurry", "hurricane"
  /// "测试" → "test", "exam", "trial"
  Future<List<DictEntry>> search(String query, {int limit = 50}) async {
    if (!_initialized || _db == null) return [];

    final q = query.trim();
    if (q.isEmpty) return [];

    if (_isChinese(q)) {
      // 中文 → 在 definition 中搜索，Collins 常用词优先 + 匹配位置 + 定义长度
      final results = await _db!.rawQuery(
        'SELECT * FROM stardict WHERE definition LIKE ? '
        'ORDER BY CASE WHEN collins >= 3 THEN 0 WHEN collins >= 1 THEN 1 ELSE 2 END, '
        'INSTR(definition, ?) ASC, LENGTH(definition) ASC, bnc ASC '
        'LIMIT ?',
        ['%$q%', q, limit],
      );
      return results.map((m) => DictEntry.fromMap(m)).toList();
    } else {
      // 英文 → 前缀搜索，利用索引
      final lowerQ = q.toLowerCase();
      final results = await _db!.rawQuery(
        'SELECT * FROM stardict WHERE word LIKE ? || \'%\' OR sw LIKE ? || \'%\' '
        'ORDER BY CASE WHEN LOWER(word) = ? THEN 0 ELSE 1 END, '
        'LENGTH(word) ASC, collins DESC, bnc ASC '
        'LIMIT ?',
        [lowerQ, lowerQ, lowerQ, limit],
      );
      return results.map((m) => DictEntry.fromMap(m)).toList();
    }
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
      'WHERE word IN ($placeholders) OR sw IN ($placeholders)',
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
