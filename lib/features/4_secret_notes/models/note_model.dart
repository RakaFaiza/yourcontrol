class SecretNoteModel {
  const SecretNoteModel({
    this.id,
    required this.title,
    required this.encryptedContent,
    required this.salt,
    required this.iv,
    required this.updatedAt,
  });

  final int? id;
  final String title;
  final String encryptedContent;
  final String salt;
  final String iv;
  final DateTime updatedAt;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'encrypted_content': encryptedContent,
      'salt': salt,
      'iv': iv,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory SecretNoteModel.fromMap(Map<String, Object?> map) {
    return SecretNoteModel(
      id: map['id'] as int?,
      title: map['title'] as String,
      encryptedContent: map['encrypted_content'] as String,
      salt: map['salt'] as String,
      iv: map['iv'] as String,
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}
