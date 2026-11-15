import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'features/savings/presentation/providers/savings_providers.dart';

class SaveMateApp extends ConsumerStatefulWidget {
  const SaveMateApp({super.key});

  @override
  ConsumerState<SaveMateApp> createState() => _SaveMateAppState();
}

class _SaveMateAppState extends ConsumerState<SaveMateApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        ref.invalidate(deviceTimezoneIdProvider);
        ref.invalidate(savingPlansProvider);
        ref.invalidate(localCalendarDateProvider);
        ref.invalidate(savingOccurrencesProvider);
        ref.invalidate(savingsProvider);
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'SaveMate',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      routerConfig: appRouter,
    );
  }
}
