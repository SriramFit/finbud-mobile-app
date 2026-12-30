import '../utils/dates.dart';

enum EntryType {
  income('Income'),
  expense('Expense'),
  cardPayment('Card bill');

  const EntryType(this.label);

  final String label;

  static EntryType fromStorage(String value) {
    return EntryType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => EntryType.expense,
    );
  }
}

enum LedgerAccount {
  bank('Bank'),
  card('Credit card');

  const LedgerAccount(this.label);

  final String label;

  static LedgerAccount fromStorage(String value) {
    return LedgerAccount.values.firstWhere(
      (account) => account.name == value,
      orElse: () => LedgerAccount.bank,
    );
  }
}

/// One ledger line: a dated amount that belongs to a member.
class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.memberId,
    this.paidByMemberId,
    required this.date,
    required this.particulars,
    required this.type,
    required this.account,
    required this.amountCents,
    this.category,
    this.note,
    this.receiptPath,
    this.receiptStoragePath,
    required this.createdAt,
  });

  final String id;
  final String memberId;

  /// When a card payment is made on behalf of another member, this is the
  /// member whose bank balance is reduced. Null means same as [memberId].
  final String? paidByMemberId;
  final DateTime date;
  final String particulars;
  final EntryType type;

  /// Where the money moved from. Income and card payments always touch the
  /// bank account; expenses can sit on either the bank or the credit card.
  final LedgerAccount account;

  /// Always stored as a positive amount. Direction comes from [type].
  final int amountCents;

  final String? category;
  final String? note;
  final String? receiptPath;
  /// Remote Supabase Storage object path (household-scoped).
  final String? receiptStoragePath;
  final DateTime createdAt;

  bool get isIncome => type == EntryType.income;

  bool get isCardPayment => type == EntryType.cardPayment;

  bool get isCardExpense =>
      type == EntryType.expense && account == LedgerAccount.card;

  bool get isBankExpense =>
      type == EntryType.expense && account == LedgerAccount.bank;

  /// Positive when the entry adds money to the family, negative otherwise.
  /// Card payments move money between accounts, so they are neutral here.
  int get signedCents {
    switch (type) {
      case EntryType.income:
        return amountCents;
      case EntryType.expense:
        return -amountCents;
      case EntryType.cardPayment:
        return 0;
    }
  }

  LedgerEntry copyWith({
    String? memberId,
    String? paidByMemberId,
    bool clearPaidBy = false,
    DateTime? date,
    String? particulars,
    EntryType? type,
    LedgerAccount? account,
    int? amountCents,
    String? category,
    String? note,
    String? receiptPath,
    String? receiptStoragePath,
    bool clearCategory = false,
    bool clearNote = false,
    bool clearReceiptPath = false,
    bool clearReceiptStoragePath = false,
  }) {
    return LedgerEntry(
      id: id,
      memberId: memberId ?? this.memberId,
      paidByMemberId: clearPaidBy
          ? null
          : (paidByMemberId ?? this.paidByMemberId),
      date: date ?? this.date,
      particulars: particulars ?? this.particulars,
      type: type ?? this.type,
      account: account ?? this.account,
      amountCents: amountCents ?? this.amountCents,
      category: clearCategory ? null : (category ?? this.category),
      note: clearNote ? null : (note ?? this.note),
      receiptPath: clearReceiptPath ? null : (receiptPath ?? this.receiptPath),
      receiptStoragePath: clearReceiptStoragePath
          ? null
          : (receiptStoragePath ?? this.receiptStoragePath),
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'member_id': memberId,
    'paid_by_member_id': paidByMemberId,
    'date': formatDateKey(date),
    'particulars': particulars,
    'type': type.name,
    'account': account.name,
    'amount_cents': amountCents,
    'category': category,
    'note': note,
    'receipt_path': receiptPath,
    'receipt_storage_path': receiptStoragePath,
    'created_at': createdAt.toIso8601String(),
  };

  static LedgerEntry fromMap(Map<String, Object?> map) => LedgerEntry(
    id: map['id']! as String,
    memberId: map['member_id']! as String,
    paidByMemberId: map['paid_by_member_id'] as String?,
    date: parseDateKey(map['date']! as String),
    particulars: map['particulars']! as String,
    type: EntryType.fromStorage(map['type']! as String),
    account: LedgerAccount.fromStorage(map['account']! as String),
    amountCents: (map['amount_cents'] as num).toInt(),
    category: map['category'] as String?,
    note: map['note'] as String?,
    receiptPath: map['receipt_path'] as String?,
    receiptStoragePath: map['receipt_storage_path'] as String?,
    createdAt: DateTime.parse(map['created_at']! as String),
  );
}
