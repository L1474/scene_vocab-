/// 取词模型 — 从卡片图片中 OCR 识别出的单词
///
/// 每个取词关联到一张卡片，记录单词文本、释义以及在图片上的位置（取词框）
class CapturedWord {
  final int? id;
  final int cardId;
  final String wordText;
  final String? meaning;
  final int? wordId; // 关联到独立的 Word 实体（加入单词本后）
  // 取词框在图片上的位置（相对于原始图片像素坐标）
  final double? rectLeft;
  final double? rectTop;
  final double? rectWidth;
  final double? rectHeight;
  final String createdAt;

  CapturedWord({
    this.id,
    required this.cardId,
    required this.wordText,
    this.meaning,
    this.wordId,
    this.rectLeft,
    this.rectTop,
    this.rectWidth,
    this.rectHeight,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'card_id': cardId,
      'word_text': wordText,
      'meaning': meaning,
      'word_id': wordId,
      'rect_left': rectLeft,
      'rect_top': rectTop,
      'rect_width': rectWidth,
      'rect_height': rectHeight,
      'created_at': createdAt,
    };
  }

  factory CapturedWord.fromMap(Map<String, dynamic> map) {
    return CapturedWord(
      id: map['id'] as int?,
      cardId: map['card_id'] as int,
      wordText: map['word_text'] as String,
      meaning: map['meaning'] as String?,
      wordId: map['word_id'] as int?,
      rectLeft: (map['rect_left'] as num?)?.toDouble(),
      rectTop: (map['rect_top'] as num?)?.toDouble(),
      rectWidth: (map['rect_width'] as num?)?.toDouble(),
      rectHeight: (map['rect_height'] as num?)?.toDouble(),
      createdAt: map['created_at'] as String,
    );
  }

  CapturedWord copyWith({
    int? id,
    int? cardId,
    String? wordText,
    String? meaning,
    int? wordId,
    double? rectLeft,
    double? rectTop,
    double? rectWidth,
    double? rectHeight,
    String? createdAt,
  }) {
    return CapturedWord(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      wordText: wordText ?? this.wordText,
      meaning: meaning ?? this.meaning,
      wordId: wordId ?? this.wordId,
      rectLeft: rectLeft ?? this.rectLeft,
      rectTop: rectTop ?? this.rectTop,
      rectWidth: rectWidth ?? this.rectWidth,
      rectHeight: rectHeight ?? this.rectHeight,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// 是否有取词框坐标
  bool get hasRect =>
      rectLeft != null &&
      rectTop != null &&
      rectWidth != null &&
      rectHeight != null;
}
