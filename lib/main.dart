import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/providers/app_providers.dart';

/// Pass `--dart-define=API_BASE_URL=http://localhost:4000` (or your deployed
/// Node.js + PostgreSQL API URL) to configure the backend base URL.
const _apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:4000',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        apiBaseUrlProvider.overrideWithValue(_apiBaseUrl),
      ],
      child: const SustSweSocietyApp(),
    ),
  );
}
