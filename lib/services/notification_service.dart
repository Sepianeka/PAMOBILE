import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();

  // Plugin lokal menampilkan notifikasi tanpa perlu server aplikasi.
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static const _expenseReminderId = 1;
  static const _manualReminderId = 2;

  static const NotificationDetails _expenseDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'coinwise_reminders',
      'Pengingat CoinWise',
      channelDescription: 'Pengingat pencatatan keuangan di CoinWise.',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
    iOS: DarwinNotificationDetails(),
  );

  // Inisialisasi plugin cukup dilakukan sekali selama aplikasi berjalan.
  static Future<void> _initialize() async {
    if (!_initialized) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _initialized = true;
    }
  }

  // Mengecek apakah pengingat berulang masih tercatat di sistem operasi.
  static Future<bool> isHourlyExpenseReminderScheduled() async {
    await _initialize();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.any((notification) => notification.id == _expenseReminderId);
  }

  // Meminta izin notifikasi sebelum notifikasi manual atau jadwal otomatis.
  static Future<bool> _requestPermission() async {
    await _initialize();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final permissionGranted = await android?.requestNotificationsPermission();
      if (permissionGranted == false ||
          await android?.areNotificationsEnabled() == false) {
        return false;
      }
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final permissionGranted = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      if (permissionGranted == false) return false;
    }
    return true;
  }

  // Menampilkan notifikasi segera saat pengguna menekan tombol.
  static Future<bool> showExpenseReminderNow() async {
    if (!await _requestPermission()) return false;
    await _plugin.show(
      id: _manualReminderId,
      title: 'Pengingat CoinWise',
      body:
          'Jangan lupa catat pengeluaranmu hari ini agar keuangan tetap terpantau.',
      notificationDetails: _expenseDetails,
    );
    return true;
  }

  // Meminta izin, mengganti jadwal lama, lalu menjadwalkan tiap satu jam.
  static Future<bool> scheduleHourlyExpenseReminder() async {
    await _plugin.cancel(id: _expenseReminderId);
    if (!await _requestPermission()) return false;

    await _plugin.periodicallyShow(
      id: _expenseReminderId,
      title: 'Pengingat CoinWise',
      body:
          'Jangan lupa catat pengeluaranmu hari ini agar keuangan tetap terpantau.',
      repeatInterval: RepeatInterval.hourly,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: _expenseDetails,
    );
    return true;
  }

  // Menonaktifkan pengingat otomatis 1 jam.
  static Future<void> cancelHourlyExpenseReminder() async {
    await _initialize();
    await _plugin.cancel(id: _expenseReminderId);
  }
}
