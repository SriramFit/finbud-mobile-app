import '../utils/dates.dart';
import 'ledger_entry.dart';

enum RecurringFrequency {
  monthly('Monthly'),
  biweekly('Biweekly'),
  weekly('Weekly');

  const RecurringFrequency(this.label);

  final String label;

  static RecurringFrequency fromStorage(String value) {
    return RecurringFrequency.values.firstWhere(
      (f) => f.name == value,
      orElse: () => RecurringFrequency.monthly,
    );
  }
}

/// A recurring income, expense, or card-bill rule that materializes due
/// [LedgerEntry] items deterministically on app launch/resume.
class RecurringRule {
  const RecurringRule({
    required this.id,
    required this.memberId,
    this.paidByMemberId,
    required this.particulars,
    required this.type,
    required this.account,
    required this.amountCents,
    this.category,
    this.note,
    required this.frequency,
    required this.dayOfMonth,
    required this.nextRunDate,
    this.lastGeneratedDate,
    this.isActive = true,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String memberId;
  final String? paidByMemberId;
  final String particulars;
  final EntryType type;
  final LedgerAccount account;
  final int amountCents;
  final String? category;
  final String? note;
  final RecurringFrequency frequency;

  /// Anchor day for monthly schedules (1–31), clamped to the target month's
  /// actual length so Jan 31 lands on Feb 28/29 and returns to Mar 31.
  final int dayOfMonth;
  final DateTime nextRunDate;
  final DateTime? lastGeneratedDate;
  final bool isActive;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  RecurringRule copyWith({
    String? memberId,
    String? paidByMemberId,
    bool clearPaidBy = false,
    String? particulars,
    EntryType? type,
    LedgerAccount? account,
    int? amountCents,
    String? category,
    bool clearCategory = false,
    String? note,
    bool clearNote = false,
    RecurringFrequency? frequency,
    int? dayOfMonth,
    DateTime? nextRunDate,
    DateTime? lastGeneratedDate,
    bool clearLastGenerated = false,
    bool? isActive,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return RecurringRule(
      id: id,
      memberId: memberId ?? this.memberId,
      paidByMemberId: clearPaidBy
          ? null
          : (paidByMemberId ?? this.paidByMemberId),
      particulars: particulars ?? this.particulars,
      type: type ?? this.type,
      account: account ?? this.account,
      amountCents: amountCents ?? this.amountCents,
      category: clearCategory ? null : (category ?? this.category),
      note: clearNote ? null : (note ?? this.note),
      frequency: frequency ?? this.frequency,
      dayOfMonth: dayOfMonth ?? this.dayOfMonth,
      nextRunDate: nextRunDate ?? this.nextRunDate,
      lastGeneratedDate: clearLastGenerated
          ? null
          : (lastGeneratedDate ?? this.lastGeneratedDate),
      isActive: isActive ?? this.isActive,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'member_id': memberId,
    'paid_by_member_id': paidByMemberId,
    'particulars': particulars,
    'type': type.name,
    'account': account.name,
    'amount_cents': amountCents,
    'category': category,
    'note': note,
    'frequency': frequency.name,
    'day_of_month': dayOfMonth,
    'next_run_date': formatDateKey(nextRunDate),
    'last_generated_date': lastGeneratedDate == null
        ? null
        : formatDateKey(lastGeneratedDate!),
    'is_active': isActive ? 1 : 0,
    'updated_at': updatedAt.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
  };

  static RecurringRule fromMap(Map<String, Object?> map) => RecurringRule(
    id: map['id']! as String,
    memberId: map['member_id']! as String,
    paidByMemberId: map['paid_by_member_id'] as String?,
    particulars: map['particulars']! as String,
    type: EntryType.fromStorage((map['type'] as String?) ?? 'expense'),
    account: LedgerAccount.fromStorage((map['account'] as String?) ?? 'bank'),
    amountCents: (map['amount_cents'] as num?)?.toInt() ?? 0,
    category: map['category'] as String?,
    note: map['note'] as String?,
    frequency: RecurringFrequency.fromStorage(
      (map['frequency'] as String?) ?? 'monthly',
    ),
    dayOfMonth: ((map['day_of_month'] as num?)?.toInt() ?? 1).clamp(1, 31),
    nextRunDate: parseDateKey(map['next_run_date']! as String),
    lastGeneratedDate: map['last_generated_date'] == null
        ? null
        : parseDateKey(map['last_generated_date']! as String),
    isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
    updatedAt:
        DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
        DateTime.now(),
    deletedAt: DateTime.tryParse((map['deleted_at'] as String?) ?? ''),
  );
}
