import 'package:go_router/go_router.dart';

import '../../features/dashboard/presentation/dashboard_page.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      name: 'dashboard',
      builder: (context, state) {
        return const DashboardPage();
      },
    ),
  ],
);
