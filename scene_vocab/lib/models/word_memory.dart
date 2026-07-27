/// 单词记忆状态模型 - 追踪每个单词的学习进度
///
/// 记忆等级（5级制）：
/// - 0: 完全陌生 — 从未见过或不记得
/// - 1: 略有印象 — 见过但想不起意思
/// - 2: 学习中   — 看到能想起大概意思
/// - 3: 基本掌握 — 能准确说出意思
/// - 4: 熟练掌握 — 能自如运用
class WordMemory {
  final int? id;
  final String word;
  final int memoryLevel; // 0-4，见上方注释
  final int reviewCount;
  final String? lastReviewed;

  static const int maxLevel = 4;
  static const int minLevel = 0;

  /// 5级记忆标签
  static const Map<int, String> levelLabels = {
    0: '完全陌生',
    1: '略有印象',
    2: '学习中',
    3: '基本掌握',
    4: '熟练掌握',
  };

  WordMemory({
    this.id,
    required this.word,
    this.memoryLevel = 0,
    this.reviewCount = 0,
    this.lastReviewed,
  });

  /// 是否已掌握（level >= 3）
  bool get isMastered => memoryLevel >= 3;

  /// 等级标签
  String get levelLabel => levelLabels[memoryLevel] ?? '未知';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'word': word,
      'memory_level': memoryLevel,
      'review_count': reviewCount,
      'last_reviewed': lastReviewed,
    };
  }

  factory WordMemory.fromMap(Map<String, dynamic> map) {
    return WordMemory(
      id: map['id'] as int?,
      word: map['word'] as String,
      memoryLevel: (map['memory_level'] as int? ?? 0).clamp(0, 4),
      reviewCount: map['review_count'] as int? ?? 0,
      lastReviewed: map['last_reviewed'] as String?,
    );
  }
}
