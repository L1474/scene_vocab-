/// 图片卡片模型 — 一张图片 = 一张卡片
///
/// 卡片是场景中"拍照取词"的载体，每张卡片包含一张图片
/// 以及从图片中 OCR 识别出的取词列表
class SceneCard {
  final int? id;
  final int sceneId;
  final String name; // 自定义名称，不命名则默认用日期
  final String? imagePath; // 图片路径
  final String createdAt;

  SceneCard({
    this.id,
    required this.sceneId,
    required this.name,
    this.imagePath,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'scene_id': sceneId,
      'name': name,
      'image_path': imagePath,
      'created_at': createdAt,
    };
  }

  factory SceneCard.fromMap(Map<String, dynamic> map) {
    return SceneCard(
      id: map['id'] as int?,
      sceneId: map['scene_id'] as int,
      name: map['name'] as String,
      imagePath: map['image_path'] as String?,
      createdAt: map['created_at'] as String,
    );
  }

  SceneCard copyWith({
    int? id,
    int? sceneId,
    String? name,
    String? imagePath,
    String? createdAt,
  }) {
    return SceneCard(
      id: id ?? this.id,
      sceneId: sceneId ?? this.sceneId,
      name: name ?? this.name,
      imagePath: imagePath ?? this.imagePath,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
