import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/platform/device_timezone_events.dart';
import 'features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'features/savings/presentation/providers/savings_providers.dart';

final timezoneChangeRefreshProvider = Provider<void>((ref) {
  ref.listen(deviceTimezoneChangeEventsProvider, (previous, next) {
    if (!next.hasValue || previous?.value == next.value) return;
    ref.invalidate(deviceTimezoneIdProvider);
    _refreshSavingPlansAfterTimezoneChange(
      () => ref.read(savingPlanTimezoneRefreshProvider.future),
    );
  });
});

void _refreshSavingPlansAfterTimezoneChange(Future<void> Function() refresh) {
  unawaited(
    refresh().catchError((Object error, StackTrace stackTrace) {
      debugPrint(
        'Could not refresh saving plans after timezone change: $error',
      );
    }),
  );
}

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
        ref.invalidate(localCalendarDateProvider);
        _refreshSavingPlansAfterTimezoneChange(
          () => ref.read(savingPlanTimezoneRefreshProvider.future),
        );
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
    ref.watch(timezoneChangeRefreshProvider);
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
