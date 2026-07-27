import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/scene.dart';
import '../models/card.dart';
import '../models/captured_word.dart';
import '../models/word.dart';
import '../models/glossary_term.dart';
import '../models/word_book.dart';
import '../models/word_memory.dart';

/// 数据库服务 - 管理 SQLite 数据库的创建、迁移和 CRUD 操作
class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'scene_vocab.db');
    return await openDatabase(
      path,
      version: 4,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createAllTables(db);
  }

  Future<void> _createAllTables(Database db) async {
    // 场景表
    await db.execute('''
      CREATE TABLE scenes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT,
        icon TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // 图片卡片表（新版：图片容器）
    await db.execute('''
      CREATE TABLE cards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scene_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        image_path TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (scene_id) REFERENCES scenes(id) ON DELETE CASCADE
      )
    ''');

    // 取词表（从卡片图片中识别的单词及其位置）
    await db.execute('''
      CREATE TABLE captured_words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        card_id INTEGER NOT NULL,
        word_text TEXT NOT NULL,
        meaning TEXT,
        word_id INTEGER,
        rect_left REAL,
        rect_top REAL,
        rect_width REAL,
        rect_height REAL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE,
        FOREIGN KEY (word_id) REFERENCES words(id) ON DELETE SET NULL
      )
    ''');

    // 单词表（独立单词实体，包含词典元数据）
    await db.execute('''
      CREATE TABLE words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        word_text TEXT NOT NULL,
        meaning TEXT NOT NULL,
        phonetic TEXT,
        example TEXT,
        notes TEXT,
        pos TEXT,
        collins INTEGER,
        oxford INTEGER,
        tag TEXT,
        bnc INTEGER,
        frq INTEGER,
        exchange TEXT,
        detail TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // 单词本表
    await db.execute('''
      CREATE TABLE word_books (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scene_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (scene_id) REFERENCES scenes(id) ON DELETE CASCADE
      )
    ''');

    // 单词本-单词 关联表
    await db.execute('''
      CREATE TABLE word_book_words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        wordbook_id INTEGER NOT NULL,
        word_id INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (wordbook_id) REFERENCES word_books(id) ON DELETE CASCADE,
        FOREIGN KEY (word_id) REFERENCES words(id) ON DELETE CASCADE
      )
    ''');

    // 术语词条表（场景词汇表）
    await db.execute('''
      CREATE TABLE glossary_terms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scene_id INTEGER NOT NULL,
        term TEXT NOT NULL,
        definition TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (scene_id) REFERENCES scenes(id) ON DELETE CASCADE
      )
    ''');

    // 术语关联词表
    await db.execute('''
      CREATE TABLE term_words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        term_id INTEGER NOT NULL,
        word TEXT NOT NULL,
        FOREIGN KEY (term_id) REFERENCES glossary_terms(id) ON DELETE CASCADE
      )
    ''');

    // 单词记忆状态表
    await db.execute('''
      CREATE TABLE word_memory (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        word TEXT NOT NULL UNIQUE,
        memory_level INTEGER NOT NULL DEFAULT 0,
        review_count INTEGER NOT NULL DEFAULT 0,
        last_reviewed TEXT
      )
    ''');

    // 核心词汇表
    await db.execute('''
      CREATE TABLE IF NOT EXISTS core_vocabulary (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        word TEXT NOT NULL,
        sw TEXT,
        phonetic TEXT,
        meaning TEXT NOT NULL,
        pos TEXT,
        collins INTEGER,
        oxford INTEGER,
        tag TEXT,
        bnc INTEGER,
        frq INTEGER,
        exchange TEXT,
        detail TEXT
      )
    ''');

    // 索引
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cards_scene ON cards(scene_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_captured_words_card ON captured_words(card_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_captured_words_word ON captured_words(word_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_words_text ON words(word_text)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_word_books_scene ON word_books(scene_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_word_book_words_wb ON word_book_words(wordbook_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_word_book_words_word ON word_book_words(word_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_glossary_terms_scene ON glossary_terms(scene_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_term_words_term ON term_words(term_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_core_word ON core_vocabulary(word)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_core_sw ON core_vocabulary(sw)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_core_collins ON core_vocabulary(collins)');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // v1 → v2：创建核心词汇表
      await db.execute('''
        CREATE TABLE IF NOT EXISTS core_vocabulary (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          word TEXT NOT NULL,
          sw TEXT,
          phonetic TEXT,
          meaning TEXT NOT NULL,
          pos TEXT,
          collins INTEGER,
          oxford INTEGER,
          tag TEXT,
          bnc INTEGER,
          frq INTEGER
        )
      ''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_core_word ON core_vocabulary(word)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_core_sw ON core_vocabulary(sw)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_core_collins ON core_vocabulary(collins)');
    }

    if (oldVersion < 3) {
      await _migrateV2toV3(db);
    }

    if (oldVersion < 4) {
      await _migrateV3toV4(db);
    }
  }

  /// v2 → v3：重构数据模型
  Future<void> _migrateV2toV3(Database db) async {
    // 1. 检查旧 cards 表是否存在
    final oldCardsExist = await _tableExists(db, 'cards');
    final hasOldCardsData = oldCardsExist &&
        (Sqflite.firstIntValue(
                await db.rawQuery('SELECT COUNT(*) FROM cards')) ??
            0) >
            0;

    // 2. 备份旧数据
    List<Map<String, dynamic>> oldCardsData = [];
    if (hasOldCardsData) {
      oldCardsData = await db.rawQuery('SELECT * FROM cards');
    }

    // 3. 检查 glossary_terms 是否有 notes 列
    final hasNotesColumn = await _columnExists(db, 'glossary_terms', 'notes');

    // 4. 删除旧表（有外键关联的先删）
    await db.execute('DROP TABLE IF EXISTS term_words');
    await db.execute('DROP TABLE IF EXISTS cards');

    // 5. 创建新表
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scene_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        image_path TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (scene_id) REFERENCES scenes(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS captured_words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        card_id INTEGER NOT NULL,
        word_text TEXT NOT NULL,
        meaning TEXT,
        word_id INTEGER,
        rect_left REAL,
        rect_top REAL,
        rect_width REAL,
        rect_height REAL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE,
        FOREIGN KEY (word_id) REFERENCES words(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        word_text TEXT NOT NULL,
        meaning TEXT NOT NULL,
        phonetic TEXT,
        example TEXT,
        notes TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS word_books (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scene_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (scene_id) REFERENCES scenes(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS word_book_words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        wordbook_id INTEGER NOT NULL,
        word_id INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (wordbook_id) REFERENCES word_books(id) ON DELETE CASCADE,
        FOREIGN KEY (word_id) REFERENCES words(id) ON DELETE CASCADE
      )
    ''');

    // 重建 term_words
    await db.execute('''
      CREATE TABLE IF NOT EXISTS term_words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        term_id INTEGER NOT NULL,
        word TEXT NOT NULL,
        FOREIGN KEY (term_id) REFERENCES glossary_terms(id) ON DELETE CASCADE
      )
    ''');

    // 如果 glossary_terms 没有 notes 列，则添加
    if (!hasNotesColumn) {
      await db.execute('ALTER TABLE glossary_terms ADD COLUMN notes TEXT');
    }

    // 6. 迁移旧卡片数据
    if (hasOldCardsData) {
      for (final old in oldCardsData) {
        final word = old['word'] as String? ?? '';
        final meaning = old['meaning'] as String? ?? '';
        final imagePath = old['image_path'] as String?;
        final createdAt = old['created_at'] as String? ?? DateTime.now().toIso8601String();
        final sceneId = old['scene_id'] as int? ?? 0;
        final phonetic = old['phonetic'] as String?;
        final example = old['example'] as String?;
        final notes = old['notes'] as String?;

        if (word.isEmpty && imagePath == null) continue;

        // 创建新卡片（名称用单词或日期）
        final cardName = word.isNotEmpty ? word : createdAt;
        final newCardId = await db.insert('cards', {
          'scene_id': sceneId,
          'name': cardName,
          'image_path': imagePath,
          'created_at': createdAt,
        });

        // 如果有单词数据，创建 Word 实体和 CapturedWord
        if (word.isNotEmpty) {
          // 创建 Word
          final wordId = await db.insert('words', {
            'word_text': word,
            'meaning': meaning,
            'phonetic': phonetic,
            'example': example,
            'notes': notes,
            'created_at': createdAt,
          });

          // 创建 CapturedWord（关联卡片和单词）
          await db.insert('captured_words', {
            'card_id': newCardId,
            'word_text': word,
            'meaning': meaning,
            'word_id': wordId,
            'created_at': createdAt,
          });
        }
      }
    }

    // 7. 创建索引
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cards_scene ON cards(scene_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_captured_words_card ON captured_words(card_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_captured_words_word ON captured_words(word_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_words_text ON words(word_text)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_word_books_scene ON word_books(scene_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_word_book_words_wb ON word_book_words(wordbook_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_word_book_words_word ON word_book_words(word_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_glossary_terms_scene ON glossary_terms(scene_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_term_words_term ON term_words(term_id)');
  }

  /// v3 → v4：扩展单词表和核心词汇表，增加词典元数据字段
  Future<void> _migrateV3toV4(Database db) async {
    // 1. 扩展 words 表
    final wordColumns = ['pos', 'collins', 'oxford', 'tag', 'bnc', 'frq', 'exchange', 'detail'];
    for (final col in wordColumns) {
      if (!await _columnExists(db, 'words', col)) {
        final colType = (col == 'collins' || col == 'oxford' || col == 'bnc' || col == 'frq')
            ? 'INTEGER'
            : 'TEXT';
        await db.execute('ALTER TABLE words ADD COLUMN $col $colType');
      }
    }

    // 2. 扩展 core_vocabulary 表
    for (final col in ['exchange', 'detail']) {
      if (!await _columnExists(db, 'core_vocabulary', col)) {
        await db.execute('ALTER TABLE core_vocabulary ADD COLUMN $col TEXT');
      }
    }

    // 3. 清空核心词汇表，触发重建（以包含新字段数据）
    await db.delete('core_vocabulary');
  }

  Future<bool> _tableExists(Database db, String table) async {
    final result = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
      [table],
    );
    return result.isNotEmpty;
  }

  Future<bool> _columnExists(Database db, String table, String column) async {
    try {
      await db.rawQuery("SELECT $column FROM $table LIMIT 0");
      return true;
    } catch (_) {
      return false;
    }
  }

  // ==================== 场景 CRUD ====================

  Future<int> insertScene(Scene scene) async {
    final db = await database;
    return await db.insert('scenes', scene.toMap()..remove('id'));
  }

  Future<List<Scene>> getScenes() async {
    final db = await database;
    final maps = await db.query('scenes', orderBy: 'created_at DESC');
    return maps.map((map) => Scene.fromMap(map)).toList();
  }

  Future<int> updateScene(Scene scene) async {
    final db = await database;
    return await db.update(
      'scenes',
      scene.toMap(),
      where: 'id = ?',
      whereArgs: [scene.id],
    );
  }

  Future<int> deleteScene(int id) async {
    final db = await database;
    return await db.delete('scenes', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== 卡片（SceneCard）CRUD ====================

  Future<int> insertCard(SceneCard card) async {
    final db = await database;
    return await db.insert('cards', card.toMap()..remove('id'));
  }

  Future<List<SceneCard>> getCards(int sceneId) async {
    final db = await database;
    final maps = await db.query(
      'cards',
      where: 'scene_id = ?',
      whereArgs: [sceneId],
      orderBy: 'created_at DESC',
    );
    return maps.map((map) => SceneCard.fromMap(map)).toList();
  }

  Future<SceneCard?> getCard(int id) async {
    final db = await database;
    final maps = await db.query('cards', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return SceneCard.fromMap(maps.first);
  }

  Future<int> getCardCount(int sceneId) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM cards WHERE scene_id = ?',
      [sceneId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> updateCard(SceneCard card) async {
    final db = await database;
    return await db.update(
      'cards',
      card.toMap(),
      where: 'id = ?',
      whereArgs: [card.id],
    );
  }

  Future<int> deleteCard(int id) async {
    final db = await database;
    return await db.delete('cards', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== 取词（CapturedWord）CRUD ====================

  Future<int> insertCapturedWord(CapturedWord cw) async {
    final db = await database;
    return await db.insert('captured_words', cw.toMap()..remove('id'));
  }

  Future<void> insertCapturedWords(List<CapturedWord> cws) async {
    final db = await database;
    final batch = db.batch();
    for (final cw in cws) {
      batch.insert('captured_words', cw.toMap()..remove('id'));
    }
    await batch.commit(noResult: true);
  }

  Future<List<CapturedWord>> getCapturedWords(int cardId) async {
    final db = await database;
    final maps = await db.query(
      'captured_words',
      where: 'card_id = ?',
      whereArgs: [cardId],
      orderBy: 'created_at ASC',
    );
    return maps.map((map) => CapturedWord.fromMap(map)).toList();
  }

  Future<int> updateCapturedWord(CapturedWord cw) async {
    final db = await database;
    return await db.update(
      'captured_words',
      cw.toMap(),
      where: 'id = ?',
      whereArgs: [cw.id],
    );
  }

  Future<int> deleteCapturedWord(int id) async {
    final db = await database;
    return await db.delete('captured_words', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== 单词（Word）CRUD ====================

  Future<int> insertWord(Word word) async {
    final db = await database;
    return await db.insert('words', word.toMap()..remove('id'));
  }

  Future<Word?> getWord(int id) async {
    final db = await database;
    final maps = await db.query('words', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return Word.fromMap(maps.first);
  }

  Future<Word?> findWordByText(String wordText) async {
    final db = await database;
    final maps = await db.query(
      'words',
      where: 'LOWER(word_text) = ?',
      whereArgs: [wordText.toLowerCase().trim()],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return Word.fromMap(maps.first);
  }

  Future<int> updateWord(Word word) async {
    final db = await database;
    return await db.update(
      'words',
      word.toMap(),
      where: 'id = ?',
      whereArgs: [word.id],
    );
  }

  Future<int> deleteWord(int id) async {
    final db = await database;
    return await db.delete('words', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== 单词本 CRUD ====================

  Future<int> insertWordBook(WordBook book) async {
    final db = await database;
    return await db.insert('word_books', book.toMap()..remove('id'));
  }

  Future<List<WordBook>> getWordBooks(int sceneId) async {
    final db = await database;
    final maps = await db.query(
      'word_books',
      where: 'scene_id = ?',
      whereArgs: [sceneId],
      orderBy: 'created_at DESC',
    );
    return maps.map((map) => WordBook.fromMap(map)).toList();
  }

  Future<WordBook?> getWordBook(int id) async {
    final db = await database;
    final maps = await db.query('word_books', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return WordBook.fromMap(maps.first);
  }

  Future<int> updateWordBook(WordBook book) async {
    final db = await database;
    return await db.update(
      'word_books',
      book.toMap(),
      where: 'id = ?',
      whereArgs: [book.id],
    );
  }

  Future<int> deleteWordBook(int id) async {
    final db = await database;
    return await db.delete('word_books', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== 单词本-单词 关联 CRUD ====================

  Future<int> addWordToBook(int wordbookId, int wordId) async {
    final db = await database;
    // 检查是否已存在
    final exist = await db.query(
      'word_book_words',
      where: 'wordbook_id = ? AND word_id = ?',
      whereArgs: [wordbookId, wordId],
    );
    if (exist.isNotEmpty) return exist.first['id'] as int;

    return await db.insert('word_book_words', {
      'wordbook_id': wordbookId,
      'word_id': wordId,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Word>> getWordsInBook(int wordbookId) async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT w.* FROM words w
      INNER JOIN word_book_words wbw ON w.id = wbw.word_id
      WHERE wbw.wordbook_id = ?
      ORDER BY wbw.created_at DESC
    ''', [wordbookId]);
    return maps.map((map) => Word.fromMap(map)).toList();
  }

  Future<int> removeWordFromBook(int wordbookId, int wordId) async {
    final db = await database;
    return await db.delete(
      'word_book_words',
      where: 'wordbook_id = ? AND word_id = ?',
      whereArgs: [wordbookId, wordId],
    );
  }

  // ==================== 术语 CRUD ====================

  Future<int> insertGlossaryTerm(GlossaryTerm term) async {
    final db = await database;
    return await db.insert('glossary_terms', term.toMap()..remove('id'));
  }

  Future<List<GlossaryTerm>> getGlossaryTerms(int sceneId) async {
    final db = await database;
    final maps = await db.query(
      'glossary_terms',
      where: 'scene_id = ?',
      whereArgs: [sceneId],
      orderBy: 'created_at DESC',
    );
    return maps.map((map) => GlossaryTerm.fromMap(map)).toList();
  }

  Future<int> updateGlossaryTerm(GlossaryTerm term) async {
    final db = await database;
    return await db.update(
      'glossary_terms',
      term.toMap(),
      where: 'id = ?',
      whereArgs: [term.id],
    );
  }

  Future<int> deleteGlossaryTerm(int id) async {
    final db = await database;
    return await db.delete('glossary_terms', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> insertTermWord(int termId, String word) async {
    final db = await database;
    await db.insert('term_words', {'term_id': termId, 'word': word});
  }

  Future<List<String>> getTermWords(int termId) async {
    final db = await database;
    final maps = await db.query(
      'term_words',
      columns: ['word'],
      where: 'term_id = ?',
      whereArgs: [termId],
    );
    return maps.map((m) => m['word'] as String).toList();
  }

  Future<int> deleteTermWord(int termId, String word) async {
    final db = await database;
    return await db.delete(
      'term_words',
      where: 'term_id = ? AND word = ?',
      whereArgs: [termId, word],
    );
  }

  // ==================== 单词记忆 CRUD ====================

  Future<WordMemory?> getWordMemory(String word) async {
    final db = await database;
    final maps = await db.query(
      'word_memory',
      where: 'word = ?',
      whereArgs: [word],
    );
    if (maps.isEmpty) return null;
    return WordMemory.fromMap(maps.first);
  }

  Future<void> updateWordMemory(WordMemory memory) async {
    final db = await database;
    await db.insert(
      'word_memory',
      memory.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<WordMemory>> getAllWordMemories() async {
    final db = await database;
    final maps = await db.query('word_memory', orderBy: 'last_reviewed ASC');
    return maps.map((map) => WordMemory.fromMap(map)).toList();
  }

  // ==================== 统计查询 ====================

  Future<int> getUniqueWordCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(DISTINCT word_text) as cnt FROM words',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<List<Map<String, dynamic>>> searchWords(String query) async {
    final db = await database;
    return await db.query(
      'words',
      where: 'word_text LIKE ? OR meaning LIKE ?',
      whereArgs: ['%$query%', '%$query%'],
      orderBy: 'created_at DESC',
    );
  }

  // ==================== 核心词汇表 ====================

  Future<bool> isCoreVocabularyPopulated() async {
    final db = await database;
    final result = await db.rawQuery('SELECT COUNT(*) as cnt FROM core_vocabulary');
    return (Sqflite.firstIntValue(result) ?? 0) > 0;
  }

  Future<void> bulkInsertCoreWords(List<Map<String, dynamic>> words) async {
    final db = await database;
    final batch = db.batch();
    for (final w in words) {
      batch.insert('core_vocabulary', {
        'word': w['word'],
        'sw': w['sw'],
        'phonetic': w['phonetic'],
        'meaning': w['meaning'],
        'pos': w['pos'],
        'collins': w['collins'],
        'oxford': w['oxford'],
        'tag': w['tag'],
        'bnc': w['bnc'],
        'frq': w['frq'],
        'exchange': w['exchange'],
        'detail': w['detail'],
      });
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> searchCore(String query, {int limit = 50}) async {
    final db = await database;
    final clean = query.toLowerCase().trim();
    return await db.query(
      'core_vocabulary',
      where: 'LOWER(word) LIKE ? OR LOWER(sw) LIKE ? OR LOWER(meaning) LIKE ?',
      whereArgs: ['%$clean%', '%$clean%', '%$clean%'],
      orderBy: 'collins DESC, bnc ASC',
      limit: limit,
    );
  }

  /// 批量查核心词库 — 一次 SQL
  Future<Map<String, String>> batchLookupCore(List<String> words) async {
    final result = <String, String>{};
    if (words.isEmpty) return result;

    final db = await database;
    final lowerWords = words.map((w) => w.toLowerCase().trim()).toList();
    final placeholders = lowerWords.map((_) => '?').join(',');
    final args = [...lowerWords, ...lowerWords]; // for word and sw

    final rows = await db.rawQuery(
      'SELECT word, meaning FROM core_vocabulary '
      'WHERE LOWER(word) IN ($placeholders) OR LOWER(sw) IN ($placeholders)',
      args,
    );

    for (final row in rows) {
      final word = (row['word']?.toString() ?? '').toLowerCase();
      final meaning = row['meaning']?.toString() ?? '';
      if (meaning.isNotEmpty && !result.containsKey(word)) {
        result[word] = meaning;
      }
    }
    return result;
  }

  Future<Map<String, dynamic>?> lookupCore(String word) async {
    final db = await database;
    final clean = word.toLowerCase().trim();
    final results = await db.query(
      'core_vocabulary',
      where: 'LOWER(word) = ? OR LOWER(sw) = ?',
      whereArgs: [clean, clean],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<List<Map<String, dynamic>>> prefixCore(String prefix, {int limit = 20}) async {
    final db = await database;
    final clean = prefix.toLowerCase().trim();
    return await db.query(
      'core_vocabulary',
      where: 'LOWER(word) LIKE ?',
      whereArgs: ['$clean%'],
      orderBy: 'collins DESC, bnc ASC',
      limit: limit,
    );
  }

  Future<int> getCoreWordCount() async {
    final db = await database;
    final result = await db.rawQuery('SELECT COUNT(*) as cnt FROM core_vocabulary');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// 关闭数据库
  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }
}
