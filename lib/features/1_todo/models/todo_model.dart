class TodoModel {
  const TodoModel({
    this.id,
    required this.title,
    required this.dueDate,
    this.isCompleted = false,
    this.completedAt,
  });

  final int? id;
  final String title;
  final String dueDate;
  final bool isCompleted;
  final DateTime? completedAt;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'due_date': dueDate,
      'is_completed': isCompleted ? 1 : 0,
      'completed_at': completedAt?.toIso8601String(),
    };
  }

  factory TodoModel.fromMap(Map<String, Object?> map) {
    final completedAtValue = map['completed_at'] as String?;
    return TodoModel(
      id: map['id'] as int?,
      title: map['title'] as String,
      dueDate: map['due_date'] as String,
      isCompleted: (map['is_completed'] as int) == 1,
      completedAt: completedAtValue == null
          ? null
          : DateTime.parse(completedAtValue),
    );
  }
}
