/// 场景模型 - 单词学习的场景/分类
class Scene {
  final int? id;
  final String name;
  final String? description;
  final String? icon;
  final String createdAt;

  Scene({
    this.id,
    required this.name,
    this.description,
    this.icon,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'icon': icon,
      'created_at': createdAt,
    };
  }

  factory Scene.fromMap(Map<String, dynamic> map) {
    return Scene(
      id: map['id'] as int?,
      name: map['name'] as String,
      description: map['description'] as String?,
      icon: map['icon'] as String?,
      createdAt: map['created_at'] as String,
    );
  }

  Scene copyWith({
    int? id,
    String? name,
    String? description,
    String? icon,
    String? createdAt,
  }) {
    return Scene(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
