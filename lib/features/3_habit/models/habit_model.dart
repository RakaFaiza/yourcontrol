class HabitModel {
  const HabitModel({
    this.id,
    required this.name,
    required this.type,
    this.effortCount = 0,
    required this.createdAt,
  });

  static const String goodType = 'GOOD';
  static const String badType = 'BAD';

  final int? id;
  final String name;
  final String type;
  final int effortCount;
  final DateTime createdAt;

  bool get isGood => type == goodType;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'type': type,
      'effort_count': effortCount,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory HabitModel.fromMap(Map<String, Object?> map) {
    return HabitModel(
      id: map['id'] as int?,
      name: map['name'] as String,
      type: map['type'] as String,
      effortCount: map['effort_count'] as int,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class HabitLogModel {
  const HabitLogModel({
    this.id,
    required this.habitId,
    required this.effortNumber,
    required this.reason,
    required this.createdAt,
  });

  final int? id;
  final int habitId;
  final int effortNumber;
  final String reason;
  final DateTime createdAt;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'habit_id': habitId,
      'effort_number': effortNumber,
      'reason': reason,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory HabitLogModel.fromMap(Map<String, Object?> map) {
    return HabitLogModel(
      id: map['id'] as int?,
      habitId: map['habit_id'] as int,
      effortNumber: map['effort_number'] as int,
      reason: map['reason'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
