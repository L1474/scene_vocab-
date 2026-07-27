/// 术语词条模型 — 场景特有的专业术语
///
/// 包含三个字段：
/// - 术语名（term）：如 "RAG"
/// - 释义（definition）：如 "Retrieval-Augmented Generation"
/// - 备注（notes）：如 "中文称为检索增强生成..."
class GlossaryTerm {
  final int? id;
  final int sceneId;
  final String term; // 术语名
  final String definition; // 释义
  final String? notes; // 备注（可选）
  final String createdAt;

  GlossaryTerm({
    this.id,
    required this.sceneId,
    required this.term,
    required this.definition,
    this.notes,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'scene_id': sceneId,
      'term': term,
      'definition': definition,
      'notes': notes,
      'created_at': createdAt,
    };
  }

  factory GlossaryTerm.fromMap(Map<String, dynamic> map) {
    return GlossaryTerm(
      id: map['id'] as int?,
      sceneId: map['scene_id'] as int,
      term: map['term'] as String,
      definition: map['definition'] as String,
      notes: map['notes'] as String?,
      createdAt: map['created_at'] as String,
    );
  }

  GlossaryTerm copyWith({
    int? id,
    int? sceneId,
    String? term,
    String? definition,
    String? notes,
    String? createdAt,
  }) {
    return GlossaryTerm(
      id: id ?? this.id,
      sceneId: sceneId ?? this.sceneId,
      term: term ?? this.term,
      definition: definition ?? this.definition,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
