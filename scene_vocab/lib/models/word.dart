/// 单词模型 — 独立的单词实体
///
/// 单词是跨场景共享的语言实体，可被多个卡片/单词本引用
class Word {
  final int? id;
  final String wordText;
  final String meaning;
  final String? phonetic;
  final String? example;
  final String? notes;
  final String createdAt;

  Word({
    this.id,
    required this.wordText,
    required this.meaning,
    this.phonetic,
    this.example,
    this.notes,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'word_text': wordText,
      'meaning': meaning,
      'phonetic': phonetic,
      'example': example,
      'notes': notes,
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
    String? createdAt,
  }) {
    return Word(
      id: id ?? this.id,
      wordText: wordText ?? this.wordText,
      meaning: meaning ?? this.meaning,
      phonetic: phonetic ?? this.phonetic,
      example: example ?? this.example,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
