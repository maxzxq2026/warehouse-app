import 'package:intl/intl.dart';

class DateCalculator {
  DateCalculator._();

  static const String dateFormatPattern = 'yyyy-MM-dd';

  /// Calculate expiry date from production date + shelf life in days.
  static DateTime calculateExpiry(DateTime productionDate, int shelfLifeDays) {
    return DateTime(
      productionDate.year,
      productionDate.month,
      productionDate.day + shelfLifeDays,
    );
  }

  /// Determine expiry status: 'expired' | 'near_expiry' | 'normal'.
  static String getExpiryStatus(DateTime expiryDate, int nearExpiryDays) {
    final daysLeft = daysUntilExpiry(expiryDate);
    if (daysLeft < 0) return 'expired';
    if (daysLeft <= nearExpiryDays) return 'near_expiry';
    return 'normal';
  }

  /// Days until expiry (negative means already expired).
  static int daysUntilExpiry(DateTime expiryDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiry = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    return expiry.difference(today).inDays;
  }

  /// Format a DateTime to 'yyyy-MM-dd' string.
  static String formatDate(DateTime date) {
    return DateFormat(dateFormatPattern).format(date);
  }

  /// Parse a 'yyyy-MM-dd' string to DateTime.
  static DateTime parseDate(String dateStr) {
    return DateFormat(dateFormatPattern).parse(dateStr);
  }

  /// Chinese display for days until expiry (e.g. "已过期5天", "今天到期", "剩余30天").
  static String formatDaysLeft(int daysLeft) {
    if (daysLeft < 0) return '已过期${-daysLeft}天'; // ignore: unnecessary_brace_in_string_interps
    if (daysLeft == 0) return '今天到期';
    return '剩余$daysLeft天';
  }
}
