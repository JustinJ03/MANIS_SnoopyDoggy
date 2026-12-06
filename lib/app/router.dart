import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/appointments/appointment_detail_screen.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/chatbot/chatbot_screen.dart';
import '../features/customers/customer_detail_screen.dart';
import '../features/customers/customers_screen.dart';
import '../features/help/help_screen.dart';
import '../features/inventory/inventory_screen.dart';
import '../features/more/more_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/requests/requests_screen.dart';
import '../features/schedule/schedule_screen.dart';
import '../features/services/service_form_screen.dart';
import '../features/services/services_screen.dart';
import 'adaptive_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final signedIn = ValueNotifier(ref.read(authControllerProvider));
  ref.listen(authControllerProvider, (_, v) => signedIn.value = v);

  GoRoute page(
    String path,
    Widget child, [
    List<RouteBase> routes = const [],
  ]) => GoRoute(path: path, builder: (_, _) => child, routes: routes);
  StatefulShellBranch branch(GoRoute route) =>
      StatefulShellBranch(routes: [route]);

  final router = GoRouter(
    initialLocation: '/schedule',
    refreshListenable: signedIn,
    redirect: (_, state) {
      final atLogin = state.matchedLocation == '/login';
      if (!signedIn.value) return atLogin ? null : '/login';
      return atLogin ? '/schedule' : null;
    },
    routes: [
      page('/login', const LoginScreen()),
      GoRoute(
        path: '/appointments/:id',
        builder: (_, s) =>
            AppointmentDetailScreen(appointmentId: s.pathParameters['id']!),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AdaptiveShell(shell: shell),
        branches: [
          branch(page('/schedule', const ScheduleScreen())),
          branch(page('/requests', const RequestsScreen())),
          branch(page('/inventory', const InventoryScreen())),
          branch(
            page('/customers', const CustomersScreen(), [
              GoRoute(
                path: ':id',
                builder: (_, s) =>
                    CustomerDetailScreen(customerId: s.pathParameters['id']!),
              ),
            ]),
          ),
          branch(
            page('/more', const MoreScreen(), [
              page('services', const ServicesScreen(), [
                page('new', const ServiceFormScreen()),
                GoRoute(
                  path: ':id',
                  builder: (_, s) =>
                      ServiceFormScreen(serviceId: s.pathParameters['id']),
                ),
              ]),
              page('reports', const ReportsScreen()),
              page('assistant', const ChatbotScreen()),
              page('help', const HelpScreen()),
            ]),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    signedIn.dispose();
  });
  return router;
});
