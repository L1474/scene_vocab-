/// 单词模型 — 独立的单词实体
///
/// 单词是跨场景共享的语言实体，可被多个卡片/单词本引用。
/// 包含完整的词典元数据（词性、星级、考试标签、词频、词形变化等）。
class Word {
  final int? id;
  final String wordText;
  final String meaning;
  final String? phonetic;
  final String? example;
  final String? notes;
  final String? pos;        // 词性 (n./v./adj./adv. 等)
  final int? collins;       // Collins 星级 (1-5)
  final int? oxford;        // Oxford 3000 频率
  final String? tag;        // 考试标签 (cet4 cet6 ky ielts toefl gre 等)
  final int? bnc;           // BNC 词频排名
  final int? frq;           // COCA 词频排名
  final String? exchange;   // 词形变化 (p:did/d:done/i:doing/...)
  final String? detail;     // 详细解释
  final String createdAt;

  Word({
    this.id,
    required this.wordText,
    required this.meaning,
    this.phonetic,
    this.example,
    this.notes,
    this.pos,
    this.collins,
    this.oxford,
    this.tag,
    this.bnc,
    this.frq,
    this.exchange,
    this.detail,
    required this.createdAt,
  });

  /// 是否有完整的词典数据（不只是基础字段）
  bool get hasRichData =>
      pos != null || collins != null || exchange != null || detail != null;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'word_text': wordText,
      'meaning': meaning,
      'phonetic': phonetic,
      'example': example,
      'notes': notes,
      'pos': pos,
      'collins': collins,
      'oxford': oxford,
      'tag': tag,
      'bnc': bnc,
      'frq': frq,
      'exchange': exchange,
      'detail': detail,
      'created_at': createdAt,
    };
  }

  factory Word.fromMap(Map<String, dynamic> map) {
    return Word(
      id: map['id'] as int?,
      wordText: map['word_text'] as String,
      meaning: map['meaning'] as String,
      phonetic: map['phonetic'] as String?,
      example: map['example'] as String?,
      notes: map['notes'] as String?,
      pos: map['pos'] as String?,
      collins: map['collins'] as int?,
      oxford: map['oxford'] as int?,
      tag: map['tag'] as String?,
      bnc: map['bnc'] as int?,
      frq: map['frq'] as int?,
      exchange: map['exchange'] as String?,
      detail: map['detail'] as String?,
      createdAt: map['created_at'] as String,
    );
  }

  Word copyWith({
    int? id,
    String? wordText,
    String? meaning,
    String? phonetic,
    String? example,
    String? notes,
    String? pos,
    int? collins,
    int? oxford,
    String? tag,
    int? bnc,
    int? frq,
    String? exchange,
    String? detail,
    String? createdAt,
  }) {
    return Word(
      id: id ?? this.id,
      wordText: wordText ?? this.wordText,
      meaning: meaning ?? this.meaning,
      phonetic: phonetic ?? this.phonetic,
      example: example ?? this.example,
      notes: notes ?? this.notes,
      pos: pos ?? this.pos,
      collins: collins ?? this.collins,
      oxford: oxford ?? this.oxford,
      tag: tag ?? this.tag,
      bnc: bnc ?? this.bnc,
      frq: frq ?? this.frq,
      exchange: exchange ?? this.exchange,
      detail: detail ?? this.detail,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
