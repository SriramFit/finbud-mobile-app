/// A recurring bill reminder for a person (credit card or mobile).
class BillReminder {
  const BillReminder({
    required this.id,
    required this.memberId,
    required this.billType, // 'creditCard' or 'mobile'
    required this.dueDay, // 1-31, day of month
    this.amountCents = 0,
    this.isActive = true,
    this.lastPaidDate,
  });

  final String id;
  final String memberId;
  final String billType;
  final int dueDay;
  final int amountCents;
  final bool isActive;
  final DateTime? lastPaidDate;

  BillReminder copyWith({
    String? billType,
    int? dueDay,
    int? amountCents,
    bool? isActive,
    DateTime? lastPaidDate,
    bool clearLastPaid = false,
  }) {
    return BillReminder(
      id: id,
      memberId: memberId,
      billType: billType ?? this.billType,
      dueDay: dueDay ?? this.dueDay,
      amountCents: amountCents ?? this.amountCents,
      isActive: isActive ?? this.isActive,
      lastPaidDate: clearLastPaid ? null : (lastPaidDate ?? this.lastPaidDate),
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'member_id': memberId,
    'bill_type': billType,
    'due_day': dueDay,
    'amount_cents': amountCents,
    'is_active': isActive ? 1 : 0,
    'last_paid_date': lastPaidDate != null
        ? '${lastPaidDate!.year}-${lastPaidDate!.month.toString().padLeft(2, '0')}-${lastPaidDate!.day.toString().padLeft(2, '0')}'
        : null,
  };

  static BillReminder fromMap(Map<String, Object?> map) => BillReminder(
    id: map['id']! as String,
    memberId: map['member_id']! as String,
    billType: map['bill_type']! as String,
    dueDay: (map['due_day'] as num?)?.toInt() ?? 1,
    amountCents: (map['amount_cents'] as num?)?.toInt() ?? 0,
    isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
    lastPaidDate: map['last_paid_date'] != null
        ? DateTime.tryParse(map['last_paid_date'] as String)
        : null,
  );

  String get billTypeLabel =>
      billType == 'creditCard' ? 'Credit Card Bill' : 'Mobile Bill';

  String get billTypeIcon => billType == 'creditCard' ? '💳' : '📱';
}
