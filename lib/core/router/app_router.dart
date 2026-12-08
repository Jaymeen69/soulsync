import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/notification_service.dart';
import 'route_names.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/presentation/screens/welcome_screen.dart';
import '../../features/auth/presentation/screens/onboarding_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/email_verification_screen.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/create_profile_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/connect/presentation/screens/connect_screen.dart';
import '../../features/together/presentation/screens/together_screen.dart';
import '../../features/memories/presentation/screens/memories_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/chat/presentation/screens/chat_screen.dart';
import '../../features/music/presentation/screens/listen_together_screen.dart';
import '../../features/safety/presentation/screens/distance_between_us_screen.dart';
import '../../features/safety/presentation/screens/driving_mode_screen.dart';
import '../../shared/widgets/main_scaffold.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AsyncValue<SoulSyncUser?>>(authProvider, (prev, next) {
    final prevUser = prev?.valueOrNull;
    final nextUser = next.valueOrNull;
    if (prevUser?.id != nextUser?.id || prevUser?.isEmailVerified != nextUser?.isEmailVerified) {
      refreshNotifier.refresh();
    }
  });
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    initialLocation: RouteNames.splash,
    refreshListenable: refreshNotifier,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final user = ref.read(authProvider).valueOrNull;
      final isAuthenticated = user != null && user.isEmailVerified;
      final isAuthRoute = [
        RouteNames.login,
        RouteNames.register,
        RouteNames.welcome,
        RouteNames.onboarding,
        RouteNames.emailVerification,
        RouteNames.forgotPassword,
        RouteNames.createProfile,
        RouteNames.splash,
      ].contains(state.matchedLocation);

      // Block unverified users strictly from accessing any protected route
      if (user != null && !user.isEmailVerified && state.matchedLocation != RouteNames.emailVerification) {
        return RouteNames.emailVerification;
      }

      // Redirect verified users with incomplete profile (e.g. new Google Sign-In) to Complete Your Profile
      if (user != null &&
          user.isEmailVerified &&
          !user.profileCompleted &&
          state.matchedLocation != RouteNames.createProfile &&
          state.matchedLocation != RouteNames.splash) {
        return RouteNames.createProfile;
      }

      // Not logged in and trying to access protected route
      if (!isAuthenticated && !isAuthRoute) {
        return RouteNames.login;
      }

      // Logged in + verified, but on auth route (except splash/create-profile)
      if (isAuthenticated &&
          isAuthRoute &&
          state.matchedLocation != RouteNames.splash &&
          state.matchedLocation != RouteNames.createProfile) {
        return RouteNames.home;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: RouteNames.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: RouteNames.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: RouteNames.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: RouteNames.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: RouteNames.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: RouteNames.emailVerification,
        builder: (context, state) {
          if (state.extra is Map<String, dynamic>) {
            final map = state.extra as Map<String, dynamic>;
            return EmailVerificationScreen(
              email: map['email'] as String?,
            );
          }
          return EmailVerificationScreen(email: state.extra as String?);
        },
      ),
      GoRoute(
        path: RouteNames.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: RouteNames.createProfile,
        builder: (context, state) => const CreateProfileScreen(),
      ),
      GoRoute(
        path: RouteNames.chat,
        builder: (context, state) => const ChatScreen(),
      ),
      GoRoute(
        path: RouteNames.music,
        builder: (context, state) => const ListenTogetherScreen(),
      ),
      GoRoute(
        path: RouteNames.safety,
        builder: (context, state) => const DistanceBetweenUsScreen(),
      ),
      GoRoute(
        path: RouteNames.drivingMode,
        builder: (context, state) => const DrivingModeScreen(),
      ),
      // Main shell with bottom navigation
      ShellRoute(
        builder: (context, state, child) => MainScaffold(child: child),
        routes: [
          GoRoute(
            path: RouteNames.home,
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: RouteNames.connect,
            builder: (context, state) => const ConnectScreen(),
          ),
          GoRoute(
            path: RouteNames.together,
            builder: (context, state) => const TogetherScreen(),
          ),
          GoRoute(
            path: RouteNames.memories,
            builder: (context, state) => const MemoriesScreen(),
          ),
          GoRoute(
            path: RouteNames.profile,
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text('Page not found: ${state.error}'),
          ],
        ),
      ),
    ),
  );
  NotificationService.onNavigateRoute = (route) => router.push(route);
  return router;
});
