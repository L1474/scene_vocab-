/// 单词本模型 — 场景内的单词集合
class WordBook {
  final int? id;
  final int sceneId;
  final String name;
  final String createdAt;

  WordBook({
    this.id,
    required this.sceneId,
    required this.name,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'scene_id': sceneId,
      'name': name,
      'created_at': createdAt,
    };
  }

  factory WordBook.fromMap(Map<String, dynamic> map) {
    return WordBook(
      id: map['id'] as int?,
      sceneId: map['scene_id'] as int,
      name: map['name'] as String,
      createdAt: map['created_at'] as String,
    );
  }

  WordBook copyWith({
    int? id,
    int? sceneId,
    String? name,
    String? createdAt,
  }) {
    return WordBook(
      id: id ?? this.id,
      sceneId: sceneId ?? this.sceneId,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// 单词本-单词 关联模型
class WordBookWord {
  final int? id;
  final int wordbookId;
  final int wordId;
  final String createdAt;

  WordBookWord({
    this.id,
    required this.wordbookId,
    required this.wordId,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'wordbook_id': wordbookId,
      'word_id': wordId,
      'created_at': createdAt,
    };
  }

  factory WordBookWord.fromMap(Map<String, dynamic> map) {
    return WordBookWord(
      id: map['id'] as int?,
      wordbookId: map['wordbook_id'] as int,
      wordId: map['word_id'] as int,
      createdAt: map['created_at'] as String,
    );
  }
}
