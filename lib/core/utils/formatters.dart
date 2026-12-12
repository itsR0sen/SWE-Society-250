import 'dart:math';
import 'package:intl/intl.dart';

class AppFormatters {
  AppFormatters._();

  static final DateFormat _shortDate = DateFormat('dd MMM');
  static final DateFormat _fullDate = DateFormat('dd MMM yyyy');
  static final DateFormat _eventMeta = DateFormat('EEE · h:mm a');
  static final DateFormat _monthYear = DateFormat('MMMM yyyy');
  static final DateFormat _monthAbbr = DateFormat('MMM');
  static final DateFormat _dayNum = DateFormat('dd');

  static String shortDate(DateTime dt) => _shortDate.format(dt);
  static String fullDate(DateTime dt) => _fullDate.format(dt);
  static String eventMeta(DateTime dt) => _eventMeta.format(dt);
  static String monthYear(DateTime dt) => _monthYear.format(dt);
  static String monthAbbr(DateTime dt) => _monthAbbr.format(dt);
  static String dayNum(DateTime dt) => _dayNum.format(dt);

  static String relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return _shortDate.format(dt);
  }

  /// Generates a high-entropy random tracking code like SWE-7K4P-92QX.
  /// Avoids ambiguous characters (0, O, 1, I, L).
  static String generateTrackingCode() {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();
    String chunk(int len) =>
        List.generate(len, (_) => chars[rand.nextInt(chars.length)]).join();
    return 'SWE-${chunk(4)}-${chunk(4)}';
  }

  static String generateMemberId(int sequence) {
    final year = DateTime.now().year;
    final padded = sequence.toString().padLeft(4, '0');
    return 'SWE-$year-$padded';
  }
}
