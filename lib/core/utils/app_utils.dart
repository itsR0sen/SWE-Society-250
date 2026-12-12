import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/models.dart';

class AppUtils {
  AppUtils._();

  static final _shortDate = DateFormat('dd MMM');
  static final _fullDate = DateFormat('dd MMM yyyy');
  static final _eventMeta = DateFormat('EEE · h:mm a');
  static final _monthYear = DateFormat('MMMM yyyy');
  static final _monthAbbr = DateFormat('MMM');
  static final _dayNum = DateFormat('dd');

  static String shortDate(DateTime dt) => _shortDate.format(dt);
  static String fullDate(DateTime dt) => _fullDate.format(dt);
  static String eventMeta(DateTime dt) => _eventMeta.format(dt);
  static String monthYear(DateTime dt) => _monthYear.format(dt);
  static String monthAbbr(DateTime dt) => _monthAbbr.format(dt);
  static String dayNum(DateTime dt) => _dayNum.format(dt);

  static String relativeTime(DateTime dt) {
    final d = DateTime.now().difference(dt);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h';
    if (d.inDays < 7) return '${d.inDays}d';
    return _shortDate.format(dt);
  }

  static String generateTrackingCode() {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    String chunk(int n) => List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
    return 'SWE-${chunk(4)}-${chunk(4)}';
  }

  static String generateMemberId(int seq) =>
      'SWE-${DateTime.now().year}-${seq.toString().padLeft(4, '0')}';

  static Future<void> openUrl(BuildContext context, String raw) async {
    final s = raw.trim();
    if (s.isEmpty) return;
    final norm = s.startsWith('http://') || s.startsWith('https://') || s.startsWith('mailto:')
        ? s
        : 'https://$s';
    final uri = Uri.tryParse(norm);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open link')));
      }
    }
  }

  static String socialUrl(String platform, String handle) {
    final v = handle.trim();
    if (v.isEmpty) return '';
    if (v.startsWith('http://') || v.startsWith('https://')) return v;
    final clean = v.startsWith('@') ? v.substring(1) : v;
    return switch (platform) {
      'linkedin' => 'https://www.linkedin.com/in/$clean',
      'github' => 'https://github.com/$clean',
      'facebook' => 'https://www.facebook.com/$clean',
      'instagram' => 'https://www.instagram.com/$clean',
      'codeforces' => 'https://codeforces.com/profile/$clean',
      _ => 'https://$clean',
    };
  }

  static Future<void> addEventToCalendar(BuildContext context, EventItem event) {
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}T${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}00Z';
    final s = event.startAt.toUtc();
    final uri = Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': event.title,
      'dates': '${fmt(s)}/${fmt(s.add(const Duration(hours: 2)))}',
      'details': event.description,
      'location': event.venue,
    });
    return openUrl(context, uri.toString());
  }
}
