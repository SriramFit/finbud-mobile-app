import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  final ValueNotifier<String?> pendingPayload = ValueNotifier<String?>(null);

  void _handleResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    pendingPayload.value = payload;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      if (kIsWeb) {
        _initialized = true;
        return;
      }
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        _initialized = true;
        return;
      }
      tz.initializeTimeZones();
      try {
        tz.setLocalLocation(tz.local);
      } catch (_) {
        tz.setLocalLocation(tz.UTC);
      }

      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const iosSettings = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _handleResponse,
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final launchPayload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && launchPayload != null && launchPayload.isNotEmpty) {
        pendingPayload.value = launchPayload;
      }

      // Create notification channel explicitly (Android 8+).
      const channel = AndroidNotificationChannel(
        'bill_reminders',
        'Bill Reminders',
        description: 'Reminders for credit card and mobile bill payments',
        importance: Importance.high,
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(channel);

      // Request notification permission (Android 13+).
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();

      _initialized = true;
    } catch (e) {
      debugPrint('Notification init failed: $e');
      _initialized = true;
    }
  }

  Future<bool> areNotificationsEnabled() async {
    await initialize();
    if (kIsWeb || Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      return false;
    }
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.areNotificationsEnabled() ?? false;
    }
    return true;
  }

  /// Show an immediate test notification to verify notifications work.
  Future<void> showTestNotification() async {
    await initialize();
    if (kIsWeb || Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      throw UnsupportedError('Notifications are only available on mobile.');
    }
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'bill_reminders',
        'Bill Reminders',
        channelDescription:
            'Reminders for credit card and mobile bill payments',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _plugin.show(
      id: 999999,
      title: 'FinBud Test',
      body: 'Notifications are working!',
      notificationDetails: details,
    );
  }

  Future<void> showBudgetAlert({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb) return;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) return;
    await initialize();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'budget_alerts',
        'Budget alerts',
        channelDescription: 'Alerts when spending crosses budget thresholds',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Schedule notifications for a bill reminder.
  /// Schedules: 7 days before, 2 days before, and on due date.
  /// On due date, schedules a daily repeating notification until cancelled.
  Future<void> scheduleBillReminder({
    required int baseId,
    required String title,
    required String body,
    required int dueDay,
    DateTime? dueDate,
    String? payload,
  }) async {
    await initialize();
    if (kIsWeb || Platform.isWindows || Platform.isLinux || Platform.isMacOS)
      return;
    final now = DateTime.now();
    var targetDate = dueDate ?? DateTime(now.year, now.month, dueDay);
    if (targetDate.isBefore(now) || targetDate.isAtSameMomentAs(now)) {
      // Move to next month.
      if (targetDate.month == 12) {
        targetDate = DateTime(targetDate.year + 1, 1, dueDay);
      } else {
        targetDate = DateTime(targetDate.year, targetDate.month + 1, dueDay);
      }
    }

    final details = NotificationDetails(
      android: const AndroidNotificationDetails(
        'bill_reminders',
        'Bill Reminders',
        channelDescription:
            'Reminders for credit card and mobile bill payments',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
    );

    Future<void> scheduleOne(
      int id,
      DateTime when,
      String msg, {
      DateTimeComponents? match,
    }) async {
      if (!when.isAfter(now)) return;
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: msg,
          scheduledDate: tz.TZDateTime.from(when, tz.local),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: match,
          payload: payload,
        );
      } catch (e) {
        debugPrint('Failed to schedule notification $id: $e');
      }
    }

    await scheduleOne(
      baseId,
      targetDate.subtract(const Duration(days: 7)),
      '$body - Due in 7 days',
    );
    await scheduleOne(
      baseId + 1,
      targetDate.subtract(const Duration(days: 2)),
      '$body - Due in 2 days',
    );
    await scheduleOne(
      baseId + 2,
      targetDate,
      '$body - Due today!',
      match: DateTimeComponents.time,
    );
  }

  /// Cancel all notifications for a bill reminder.
  Future<void> cancelBillReminder(int baseId) async {
    await initialize();
    if (kIsWeb || Platform.isWindows || Platform.isLinux || Platform.isMacOS)
      return;
    await _plugin.cancel(id: baseId);
    await _plugin.cancel(id: baseId + 1);
    await _plugin.cancel(id: baseId + 2);
  }

  Future<void> scheduleWeeklyDigest({
    required String body,
  }) async {
    if (kIsWeb) return;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) return;
    await initialize();
    const id = 990001;
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, 18);
    while (scheduled.weekday != DateTime.sunday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'weekly_digest',
        'Weekly digest',
        channelDescription: 'Weekly spending recap',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: 'Weekly spending recap',
        body: body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        payload: 'weekly',
      );
    } catch (e) {
      debugPrint('Failed to schedule weekly digest: $e');
    }
  }

  Future<void> cancelWeeklyDigest() async {
    await initialize();
    if (kIsWeb || Platform.isWindows || Platform.isLinux || Platform.isMacOS) return;
    await _plugin.cancel(id: 990001);
  }

  /// Cancel all notifications.
  Future<void> cancelAll() async {
    await initialize();
    await _plugin.cancelAll();
  }
}
