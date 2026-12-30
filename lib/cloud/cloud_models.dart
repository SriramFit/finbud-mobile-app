import '../models/ledger_entry.dart';
import '../models/member.dart';

/// The signed-in account behind the shared ledger.
class CloudSession {
  const CloudSession({required this.userId, required this.email});

  final String userId;
  final String email;
}

/// One person who can open the shared household.
class HouseholdPerson {
  const HouseholdPerson({
    required this.userId,
    required this.email,
    required this.role,
  });

  final String userId;
  final String email;
  final String role;

  bool get isOwner => role == 'owner';

  String get label {
    if (email.isEmpty) return isOwner ? 'Owner' : 'Member';
    return email;
  }
}

/// The household every connected device reads from and writes to.
class HouseholdInfo {
  const HouseholdInfo({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.people,
    this.currencyCode,
  });

  final String id;
  final String name;
  final String ownerId;
  final List<HouseholdPerson> people;
  final String? currencyCode;

  HouseholdPerson? personByUserId(String userId) {
    for (final p in people) {
      if (p.userId == userId) return p;
    }
    return null;
  }

  HouseholdPerson? get owner {
    for (final person in people) {
      if (person.userId == ownerId) return person;
    }
    return null;
  }
}

class HouseholdProfile {
  const HouseholdProfile({
    required this.userId,
    this.displayName,
    this.phone,
    this.photoPath,
    this.photoStoragePath,
    this.updatedAt,
  });

  final String userId;
  final String? displayName;
  final String? phone;
  final String? photoPath;
  final String? photoStoragePath;
  final DateTime? updatedAt;
}

/// An invitation addressed to a Gmail address that has not been accepted yet.
class HouseholdInvite {
  const HouseholdInvite({
    required this.id,
    required this.householdName,
    required this.invitedByEmail,
    this.createdAt,
  });

  final String id;
  final String householdName;
  final String invitedByEmail;
  final DateTime? createdAt;
}

/// A complete snapshot of the shared ledger.
class RemoteLedger {
  const RemoteLedger({required this.members, required this.entries});

  final List<Member> members;
  final List<LedgerEntry> entries;

  bool get isEmpty => members.isEmpty && entries.isEmpty;
}

/// A household-level custom category (shared across devices).
class HouseholdCategory {
  const HouseholdCategory({required this.kind, required this.name});

  final String kind; // expense | income | card_payment
  final String name;
}

/// A household-level budget (shared across devices).
class HouseholdBudget {
  const HouseholdBudget({
    required this.id,
    this.memberId,
    required this.category,
    required this.monthlyLimitCents,
    this.isActive = true,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String? memberId;
  final String category;
  final int monthlyLimitCents;
  final bool isActive;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

/// A household-level recurring transaction rule (shared across devices).
class HouseholdRecurringRule {
  const HouseholdRecurringRule({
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
  final String type; // income | expense | cardPayment
  final String account; // bank | card
  final int amountCents;
  final String? category;
  final String? note;
  final String frequency; // monthly | biweekly | weekly
  final int dayOfMonth;
  final DateTime nextRunDate;
  final DateTime? lastGeneratedDate;
  final bool isActive;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}
