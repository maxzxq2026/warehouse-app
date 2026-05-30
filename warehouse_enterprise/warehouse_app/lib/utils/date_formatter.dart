/// 全局统一的日期格式化工具。
/// 所有日期进数据库前都必须经过这个工具格式化，
/// 确保存储格式统一为 YYYY-MM-DD，避免 SQLite 字符串比较出错。
class DateFormatter {
  DateFormatter._();

  /// 格式化为 YYYY-MM-DD（存入数据库的标准格式）
  static String toDB(DateTime date) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  /// 从数据库字符串解析为 DateTime。
  /// 兼容处理：如果带 T 时间后缀，只取 T 前面的部分。
  static DateTime fromDB(String dateStr) {
    final clean = dateStr.contains('T') ? dateStr.split('T').first : dateStr;
    return DateTime.parse(clean);
  }

  /// 获取今天的日期字符串 YYYY-MM-DD
  static String today() {
    return toDB(DateTime.now());
  }

  /// 格式化为中文显示用：YYYY年MM月DD日
  static String toChinese(DateTime date) {
    return '${date.year}年${date.month}月${date.day}日';
  }

  /// 安全解析数据库中的日期字符串
  /// 兼容格式：YYYY-MM-DD / YYYY-MM-DDTHH:mm:ss / YYYY/MM/DD / 时间戳
  static DateTime? tryParseDBDate(dynamic value) {
    if (value == null) return null;

    final str = value.toString().trim();
    if (str.isEmpty) return null;

    // 情况1：纯日期 YYYY-MM-DD（长度10）
    if (str.length == 10 && str.contains('-')) {
      try { return DateTime.parse(str); } catch (_) {}
    }

    // 情况2：ISO8601 带时间 2026-06-30T00:00:00
    if (str.contains('T')) {
      try { return DateTime.parse(str); } catch (_) {}
    }

    // 情况3：斜杠格式 2026/06/30
    if (str.contains('/')) {
      try { return DateTime.parse(str.replaceAll('/', '-')); } catch (_) {}
    }

    // 情况4：纯数字时间戳
    if (RegExp(r'^\d{13}$').hasMatch(str)) {
      try { return DateTime.fromMillisecondsSinceEpoch(int.parse(str)); } catch (_) {}
    }
    if (RegExp(r'^\d{10}$').hasMatch(str)) {
      try { return DateTime.fromMillisecondsSinceEpoch(int.parse(str) * 1000); } catch (_) {}
    }

    // 兜底：取前10个字符尝试解析
    if (str.length > 10) {
      try { return DateTime.parse(str.substring(0, 10)); } catch (_) {}
    }

    return null;
  }

  /// 计算剩余天数（到期日 - 今天），返回 null 表示解析失败
  static int? daysUntilExpiry(dynamic expiryDateValue) {
    final expiry = tryParseDBDate(expiryDateValue);
    if (expiry == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiryDay = DateTime(expiry.year, expiry.month, expiry.day);
    return expiryDay.difference(today).inDays;
  }

  /// 判断效期状态
  static String getExpiryStatus(dynamic expiryDateValue, int nearExpiryDays) {
    final diff = daysUntilExpiry(expiryDateValue);
    if (diff == null) return 'unknown';
    if (diff < 0) return 'expired';
    if (diff <= nearExpiryDays) return 'near_expiry';
    return 'normal';
  }

  /// 格式化保质期为中文
  static String shelfLifeToChinese(int days) {
    if (days >= 365) {
      final years = days ~/ 365;
      final remainDays = days % 365;
      if (remainDays == 0) return '$years年';
      return '$years年$remainDays天';
    } else if (days >= 30) {
      final months = days ~/ 30;
      final remainDays = days % 30;
      if (remainDays == 0) return '$months个月';
      return '$months个月$remainDays天';
    }
    return '$days天';
  }
}
