import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/models.dart';

class LinkLauncher {
  LinkLauncher._();

  static Future<void> openUrl(BuildContext context, String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;
    final normalized = trimmed.startsWith('http://') ||
            trimmed.startsWith('https://') ||
            trimmed.startsWith('mailto:')
        ? trimmed
        : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid link')),
        );
      }
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open link')),
      );
    }
  }

  static Future<void> openEmail(BuildContext context, String email) async {
    if (email.trim().isEmpty) return;
    await openUrl(context, 'mailto:${email.trim()}');
  }

  static String socialUrl(String platform, String handleOrUrl) {
    final v = handleOrUrl.trim();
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

  static Future<void> addEventToGoogleCalendar(
    BuildContext context,
    EventItem event,
  ) async {
    final startUtc = event.startAt.toUtc();
    final endUtc = startUtc.add(const Duration(hours: 2));
    String fmt(DateTime d) {
      final y = d.year.toString().padLeft(4, '0');
      final m = d.month.toString().padLeft(2, '0');
      final day = d.day.toString().padLeft(2, '0');
      final h = d.hour.toString().padLeft(2, '0');
      final min = d.minute.toString().padLeft(2, '0');
      return '$y$m${day}T$h${min}00Z';
    }

    final uri = Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': event.title,
      'dates': '${fmt(startUtc)}/${fmt(endUtc)}',
      'details': event.description,
      'location': event.venue,
    });
    await openUrl(context, uri.toString());
  }
}
