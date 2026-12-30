import 'package:flutter/material.dart';

import '../utils/dates.dart';

/// A person in the household. Each member keeps their own bank account and
/// credit card, exactly like the separate columns in the family spreadsheet.
class Member {
  const Member({
    required this.id,
    required this.name,
    required this.colorValue,
    this.openingBankCents = 0,
    this.openingCardCents = 0,
    required this.openingDate,
    this.sortOrder = 0,
    this.archived = false,
    this.email,
  });

  final String id;
  final String name;

  /// Stored as an ARGB int so it round-trips through SQLite.
  final int colorValue;

  /// Balance in the bank account at the start of [openingDate]'s month.
  final int openingBankCents;

  /// Outstanding credit card balance at the start of [openingDate]'s month.
  final int openingCardCents;

  /// The month containing this date is where the opening balances apply.
  final DateTime openingDate;

  final int sortOrder;
  final bool archived;
  final String? email;

  Color get color => Color(colorValue);

  String get initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  Member copyWith({
    String? name,
    int? colorValue,
    int? openingBankCents,
    int? openingCardCents,
    DateTime? openingDate,
    int? sortOrder,
    bool? archived,
    String? email,
    bool clearEmail = false,
  }) {
    return Member(
      id: id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      openingBankCents: openingBankCents ?? this.openingBankCents,
      openingCardCents: openingCardCents ?? this.openingCardCents,
      openingDate: openingDate ?? this.openingDate,
      sortOrder: sortOrder ?? this.sortOrder,
      archived: archived ?? this.archived,
      email: clearEmail ? null : (email ?? this.email),
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'color': colorValue,
    'opening_bank_cents': openingBankCents,
    'opening_card_cents': openingCardCents,
    'opening_date': formatDateKey(openingDate),
    'sort_order': sortOrder,
    'archived': archived ? 1 : 0,
    'email': email,
  };

  static Member fromMap(Map<String, Object?> map) => Member(
    id: map['id']! as String,
    name: map['name']! as String,
    colorValue: (map['color'] as num?)?.toInt() ?? 0xFF0E7A63,
    openingBankCents: (map['opening_bank_cents'] as num?)?.toInt() ?? 0,
    openingCardCents: (map['opening_card_cents'] as num?)?.toInt() ?? 0,
    openingDate: parseDateKey(map['opening_date']! as String),
    sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
    archived: ((map['archived'] as num?)?.toInt() ?? 0) == 1,
    email: map['email'] as String?,
  );
}
