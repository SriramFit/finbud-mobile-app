class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetCents,
    required this.savedCents,
    this.kind = 'goal',
    this.isActive = true,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final int targetCents;
  final int savedCents;
  final String kind; // goal | payoff
  final bool isActive;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  double get progress => targetCents <= 0 ? 0 : (savedCents / targetCents).clamp(0, 1);
  bool get isDone => targetCents > 0 && savedCents >= targetCents;

  SavingsGoal copyWith({
    String? name,
    int? targetCents,
    int? savedCents,
    String? kind,
    bool? isActive,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => SavingsGoal(
    id: id,
    name: name ?? this.name,
    targetCents: targetCents ?? this.targetCents,
    savedCents: savedCents ?? this.savedCents,
    kind: kind ?? this.kind,
    isActive: isActive ?? this.isActive,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'target_cents': targetCents,
    'saved_cents': savedCents,
    'kind': kind,
    'is_active': isActive ? 1 : 0,
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };

  static SavingsGoal fromMap(Map<String, Object?> map) => SavingsGoal(
    id: map['id'] as String,
    name: (map['name'] as String?) ?? '',
    targetCents: (map['target_cents'] as int?) ?? 0,
    savedCents: (map['saved_cents'] as int?) ?? 0,
    kind: (map['kind'] as String?) ?? 'goal',
    isActive: (map['is_active'] as int? ?? 1) == 1,
    updatedAt: DateTime.tryParse((map['updated_at'] as String?) ?? '') ?? DateTime.now().toUtc(),
    deletedAt: DateTime.tryParse((map['deleted_at'] as String?) ?? ''),
  );
}
