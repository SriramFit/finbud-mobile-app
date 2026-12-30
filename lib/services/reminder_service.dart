import '../models/bill_reminder.dart';
import '../utils/money.dart';
import 'notification_service.dart';

/// Handles reminder scheduling/domain calculations (no UI state).
class ReminderService {
  const ReminderService();

  int notificationBaseId(String reminderId) {
    // Stable FNV-1a hash (Dart's String.hashCode is not stable across runs).
    var hash = 0x811c9dc5;
    for (final code in reminderId.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return (hash % 100000) * 10;
  }

  DateTime nextDueDate(int dueDay, {required DateTime from}) {
    final day = dueDay.clamp(1, 28);
    var due = DateTime(from.year, from.month, day);
    if (!due.isAfter(from)) {
      due = DateTime(from.year, from.month + 1, day);
    }
    return due;
  }

  Future<void> schedule({
    required BillReminder reminder,
    required String memberName,
  }) async {
    final baseId = notificationBaseId(reminder.id);
    if (!reminder.isActive) {
      await NotificationService.instance.cancelBillReminder(baseId);
      return;
    }
    final dueDate = nextDueDate(reminder.dueDay, from: DateTime.now());
    await NotificationService.instance.scheduleBillReminder(
      baseId: baseId,
      title: '$memberName - ${reminder.billTypeLabel}',
      body: 'Payment of ${formatMoney(reminder.amountCents)} is due',
      dueDay: reminder.dueDay,
      dueDate: dueDate,
      payload: 'bill:${reminder.memberId}:${reminder.amountCents}:${reminder.billType}',
    );
  }

  Future<void> cancel(String reminderId) async {
    final baseId = notificationBaseId(reminderId);
    await NotificationService.instance.cancelBillReminder(baseId);
  }
}
