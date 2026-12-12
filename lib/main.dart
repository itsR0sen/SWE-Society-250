import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/data/api_repository.dart';
import 'core/data/app_repository.dart';
import 'core/data/demo_repository.dart';
import 'core/data/firestore_repository.dart';
import 'core/providers/app_providers.dart';

/// Pass `--dart-define=API_BASE_URL=http://localhost:4000` (or your deployed
/// Node.js + PostgreSQL API URL) to run against the PostgreSQL backend.
const _apiBaseUrl = String.fromEnvironment('API_BASE_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AppRepository repository;
  if (_apiBaseUrl.isNotEmpty) {
    repository = ApiRepository(baseUrl: _apiBaseUrl);
  } else {
    try {
      await Firebase.initializeApp();
      repository = FirestoreRepository();
    } catch (_) {
      // Runs in interactive local preview mode until API_BASE_URL or Firebase is configured.
      repository = DemoRepository();
    }
  }

  runApp(
    ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repository),
      ],
      child: const SustSweSocietyApp(),
    ),
  );
}
