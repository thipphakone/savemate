import 'package:go_router/go_router.dart';

import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/saving_plans/domain/entities/saving_plan.dart';
import '../../features/saving_plans/presentation/saving_plan_form_page.dart';
import '../../features/saving_plans/presentation/archived_saving_plans_page.dart';
import '../../features/saving_plans/presentation/completed_saving_plans_page.dart';
import '../../features/saving_plans/presentation/saving_plans_page.dart';
import '../../features/savings/presentation/saving_occurrences_page.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      name: 'dashboard',
      builder: (context, state) => const DashboardPage(),
    ),
    GoRoute(
      path: '/plans',
      name: 'saving-plans',
      builder: (context, state) => const SavingPlansPage(),
      routes: [
        GoRoute(
          path: 'archived',
          name: 'archived-saving-plans',
          builder: (context, state) => const ArchivedSavingPlansPage(),
        ),
        GoRoute(
          path: 'completed',
          name: 'completed-saving-plans',
          builder: (context, state) => const CompletedSavingPlansPage(),
        ),
        GoRoute(
          path: 'new',
          name: 'new-saving-plan',
          builder: (context, state) => const SavingPlanFormPage(),
        ),
        GoRoute(
          path: ':planId/edit',
          name: 'edit-saving-plan',
          builder: (context, state) =>
              SavingPlanFormPage(initialPlan: state.extra as SavingPlan?),
        ),
        GoRoute(
          path: ':planId/occurrences',
          name: 'saving-occurrences',
          builder: (context, state) => SavingOccurrencesPage(
            planId: state.pathParameters['planId']!,
            planName: (state.extra as String?) ?? 'Saving occurrences',
          ),
        ),
      ],
    ),
  ],
);
