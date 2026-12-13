import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../../../../core/database/database_provider.dart';
import '../../../notifications/presentation/providers/notification_providers.dart';
import '../../data/datasources/saving_plan_local_datasource.dart';
import '../../data/repositories/saving_plan_repository_impl.dart';
import '../../domain/entities/saving_plan.dart';
import '../../domain/repositories/saving_plan_repository.dart';
import '../../domain/services/schedule_generator.dart';

final scheduleGeneratorProvider = Provider<ScheduleGenerator>((ref) {
  return const ScheduleGenerator();
});

final savingPlanLocalDataSourceProvider = Provider<SavingPlanLocalDataSource>((
  ref,
) {
  return SavingPlanLocalDataSource(ref.watch(databaseProvider));
});

final savingPlanRepositoryProvider = Provider<SavingPlanRepository>((ref) {
  return SavingPlanRepositoryImpl(
    ref.watch(savingPlanLocalDataSourceProvider),
    scheduleGenerator: ref.watch(scheduleGeneratorProvider),
    notificationSynchronizer: ref.watch(
      notificationLifecycleSynchronizerProvider,
    ),
  );
});

final deviceTimezoneIdProvider = FutureProvider<String>((ref) async {
  final timezone = await FlutterTimezone.getLocalTimezone();
  return timezone.identifier;
});

final savingPlanTimezoneRefreshProvider = FutureProvider<void>((ref) async {
  final repository = ref.watch(savingPlanRepositoryProvider);
  final timezoneId = await ref.watch(deviceTimezoneIdProvider.future);
  await repository.refreshUpcomingOccurrences(timezoneId: timezoneId);
});

final savingPlansProvider = FutureProvider<List<SavingPlan>>((ref) async {
  final repository = ref.watch(savingPlanRepositoryProvider);
  await ref.watch(savingPlanTimezoneRefreshProvider.future);
  return (await repository.getAll())
      .where((plan) => plan.status != SavingPlanStatus.completed)
      .toList();
});

final completedSavingPlansProvider = FutureProvider<List<SavingPlan>>((ref) {
  return ref.watch(savingPlanRepositoryProvider).getCompleted();
});

final archivedSavingPlansProvider = FutureProvider<List<SavingPlan>>((
  ref,
) async {
  final plans = await ref
      .watch(savingPlanRepositoryProvider)
      .getAll(includeArchived: true);
  return plans
      .where((plan) => plan.status == SavingPlanStatus.archived)
      .toList();
});
