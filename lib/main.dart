import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/data/app_repository.dart';
import 'core/data/demo_repository.dart';
import 'core/data/firestore_repository.dart';
import 'core/providers/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AppRepository repository;
  try {
    await Firebase.initializeApp();
    repository = FirestoreRepository();
  } catch (_) {
    // Runs in interactive local preview mode until Firebase is configured
    // via `flutterfire configure` (see README.md).
    repository = DemoRepository();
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
