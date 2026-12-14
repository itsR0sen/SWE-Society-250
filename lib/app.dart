import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/providers/app_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

class SustSweSocietyApp extends ConsumerStatefulWidget {
  const SustSweSocietyApp({super.key});

  @override
  ConsumerState<SustSweSocietyApp> createState() => _SustSweSocietyAppState();
}

class _SustSweSocietyAppState extends ConsumerState<SustSweSocietyApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref
        .read(appResumedProvider.notifier)
        .setResumed(state == AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'SUST SWE Society',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: router,
    );
  }
}
