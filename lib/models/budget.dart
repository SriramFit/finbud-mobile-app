class Budget {
  const Budget({
    required this.id,
    this.memberId,
    required this.category,
    required this.monthlyLimitCents,
    this.isActive = true,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;

  /// Null means household-wide budget.
  final String? memberId;
  final String category;
  final int monthlyLimitCents;
  final bool isActive;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  Budget copyWith({
    String? id,
    String? memberId,
    bool clearMemberId = false,
    String? category,
    int? monthlyLimitCents,
    bool? isActive,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Budget(
      id: id ?? this.id,
      memberId: clearMemberId ? null : (memberId ?? this.memberId),
      category: category ?? this.category,
      monthlyLimitCents: monthlyLimitCents ?? this.monthlyLimitCents,
      isActive: isActive ?? this.isActive,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'member_id': memberId,
    'category': category,
    'monthly_limit_cents': monthlyLimitCents,
    'is_active': isActive ? 1 : 0,
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };

  static Budget fromMap(Map<String, Object?> map) => Budget(
    id: map['id']! as String,
    memberId: map['member_id'] as String?,
    category: map['category']! as String,
    monthlyLimitCents: (map['monthly_limit_cents'] as num?)?.toInt() ?? 0,
    isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
    updatedAt:
        DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
        DateTime.now(),
    deletedAt: DateTime.tryParse((map['deleted_at'] as String?) ?? ''),
  );
}
