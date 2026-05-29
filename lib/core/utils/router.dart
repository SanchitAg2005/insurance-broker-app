import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth_providers.dart';
import '../../screens/auth/login_screen.dart';
import '../../screens/dashboard/dashboard_screen.dart';
import '../../screens/clients/client_details_screen.dart';
import '../../screens/clients/client_form_screen.dart';
import '../../screens/policies/policy_details_screen.dart';
import '../../screens/policies/policy_form_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider).value;
  final user = authState?.session?.user ?? ref.watch(currentUserProvider);

  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final isLoggingIn = state.uri.path == '/login';

      if (user == null) {
        // If not logged in and not on login page, redirect to login
        return isLoggingIn ? null : '/login';
      }

      // If logged in, redirect away from login page to dashboard
      if (isLoggingIn) {
        return '/';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: '/clients/new',
        builder: (context, state) => const ClientFormScreen(),
      ),
      GoRoute(
        path: '/clients/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return ClientDetailsScreen(clientId: id);
        },
      ),
      GoRoute(
        path: '/clients/:id/edit',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return ClientFormScreen(clientId: id);
        },
      ),
      GoRoute(
        path: '/clients/:id/policies/new',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PolicyFormScreen(clientId: id);
        },
      ),
      GoRoute(
        path: '/policies/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PolicyDetailsScreen(policyId: id);
        },
      ),
      GoRoute(
        path: '/policies/:id/edit',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PolicyFormScreen(policyId: id);
        },
      ),
    ],
  );
});
