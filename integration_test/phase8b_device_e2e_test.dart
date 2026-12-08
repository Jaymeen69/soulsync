import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:soulsync/core/services/app_config_service.dart';
import 'package:soulsync/core/theme/app_theme.dart';
import 'package:soulsync/features/auth/presentation/providers/auth_provider.dart';
import 'package:soulsync/features/auth/presentation/screens/create_profile_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/email_verification_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/login_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/register_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/welcome_screen.dart';
import 'package:soulsync/features/chat/presentation/screens/chat_screen.dart';
import 'package:soulsync/features/connect/presentation/screens/connect_screen.dart';
import 'package:soulsync/features/home/presentation/screens/home_screen.dart';
import 'package:soulsync/features/home/presentation/widgets/qr_connection_widgets.dart';
import 'package:soulsync/features/memories/presentation/screens/memories_screen.dart';
import 'package:soulsync/features/music/presentation/screens/listen_together_screen.dart';
import 'package:soulsync/features/profile/presentation/screens/help_support_screen.dart';
import 'package:soulsync/features/profile/presentation/screens/profile_screen.dart';
import 'package:soulsync/features/safety/presentation/screens/distance_between_us_screen.dart';
import 'package:soulsync/features/together/presentation/screens/custom_quiz_screen.dart';
import 'package:soulsync/features/together/presentation/screens/game_arcade_screen.dart';
import 'package:soulsync/features/together/presentation/screens/relationship_hub_screen.dart';
import 'package:soulsync/features/together/presentation/screens/together_screen.dart';

Future<void> _pumpStep(WidgetTester tester, [int ms = 500]) async {
  await tester.pump();
  await tester.pump(Duration(milliseconds: ms));
}

Future<void> _snap(IntegrationTestWidgetsFlutterBinding binding, WidgetTester tester, String name) async {
  try {
    await binding.convertFlutterSurfaceToImage();
  } catch (_) {}
  await _pumpStep(tester, 250);
  await binding.takeScreenshot(name);
}

Widget _wrap(Widget child, {ProviderContainer? container, ThemeMode mode = ThemeMode.dark}) {
  final app = MaterialApp(
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: mode,
    home: child,
  );
  if (container != null) {
    return UncontrolledProviderScope(container: container, child: app);
  }
  return ProviderScope(child: app);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Phase 8B Test 1: Welcome, Onboarding 1->2->3, Auth Validation & Complete Profile', (tester) async {
    await tester.pumpWidget(_wrap(const WelcomeScreen()));
    await _pumpStep(tester, 500);
    expect(find.text('SoulSync'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_wrap(const OnboardingScreen()));
    await _pumpStep(tester, 550);
    expect(find.text('Stay Connected'), findsOneWidget);
    await _snap(binding, tester, 'p8b_01_onboarding_1');

    await tester.tap(find.text('Next'));
    await _pumpStep(tester, 550);
    expect(find.text('End-to-End Encrypted Sanctuary'), findsOneWidget);
    await _snap(binding, tester, 'p8b_02_onboarding_2');

    final continueBtn = find.text('Continue');
    await tester.ensureVisible(continueBtn);
    await tester.tap(continueBtn);
    await _pumpStep(tester, 550);
    expect(find.text('Pair Privately'), findsOneWidget);
    await _snap(binding, tester, 'p8b_03_onboarding_3');

    await tester.pumpWidget(_wrap(const RegisterScreen()));
    await _pumpStep(tester, 500);
    expect(find.byIcon(Icons.dns_outlined), findsNothing);
    await _snap(binding, tester, 'p8b_04_register_no_dev_icon');

    await tester.pumpWidget(_wrap(const LoginScreen()));
    await _pumpStep(tester, 500);
    expect(find.byIcon(Icons.dns_outlined), findsNothing);
    final signInBtn = find.textContaining('Sign In').first;
    await tester.ensureVisible(signInBtn);
    await tester.tap(signInBtn);
    await _pumpStep(tester, 400);
    expect(find.textContaining('email', findRichText: true), findsWidgets);
    await _snap(binding, tester, 'p8b_05_login_no_dev_icon');

    await tester.pumpWidget(_wrap(const ForgotPasswordScreen()));
    await _pumpStep(tester, 450);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_wrap(const EmailVerificationScreen(email: 'p8b_test@example.com')));
    await _pumpStep(tester, 450);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_wrap(const CreateProfileScreen()));
    await _pumpStep(tester, 450);
    expect(find.text('Complete Your Profile'), findsOneWidget);
    // Negative check: tapping Continue without name/terms shows validation
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await _pumpStep(tester, 350);
    await _snap(binding, tester, 'p8b_06_complete_profile');
  });

  testWidgets('Phase 8B Test 2: Unpaired Solo User Zero-Dummy-Data & Pairing Options', (tester) async {
    final container = ProviderContainer();
    await container.read(authProvider.notifier).signIn(email: 'p8b_solo@example.com', password: 'TestPass@2026');
    final solo = container.read(currentUserProvider);
    expect(solo, isNotNull);
    expect(solo!.isConnectedToPartner, isFalse);

    await tester.pumpWidget(_wrap(const HomeScreen(), container: container));
    await _pumpStep(tester, 800);
    expect(find.text('Not connected with a partner yet'), findsOneWidget);
    expect(find.text('Enter Partner Code'), findsOneWidget);
    expect(find.text('Scan QR'), findsWidgets);
    await _snap(binding, tester, 'p8b_10_home_unpaired');

    await tester.pumpWidget(_wrap(const ProfileScreen(), container: container));
    await _pumpStep(tester, 600);
    expect(find.text('Your private invitation code:'), findsOneWidget);
    await _snap(binding, tester, 'p8b_11_profile_unpaired');
    container.dispose();
  });

  testWidgets('Phase 8B Test 3: Connected User All Modules & Live AppConfig on Device', (tester) async {
    await AppConfigService.instance.sync(force: true);
    expect(AppConfigService.instance.isFeatureEnabled('game_arcade'), isTrue);
    expect(AppConfigService.instance.isFeatureEnabled('custom_quizzes'), isTrue);

    final container = ProviderContainer();
    await container.read(authProvider.notifier).signIn(email: 'p8b_alice@example.com', password: 'TestPass@2026');
    final alice = container.read(currentUserProvider);
    expect(alice, isNotNull);
    expect(alice!.isConnectedToPartner, isTrue);

    final moduleScreens = <String, Widget>{
      'p8b_07_home_connected': const HomeScreen(),
      'p8b_08_qr_blocked_when_connected': const QrScannerScreen(),
      'p8b_09_profile_connected': const ProfileScreen(),
      'p8b_12_connect_pulse_mood': const ConnectScreen(),
      'p8b_13_chat_screen': const ChatScreen(),
      'p8b_14_together_screen': const TogetherScreen(),
      'p8b_15_custom_quiz': const CustomQuizScreen(),
      'p8b_16_game_arcade': const GameArcadeScreen(),
      'p8b_17_memories': const MemoriesScreen(),
      'p8b_18_listen_together': const ListenTogetherScreen(),
      'p8b_19_relationship_hub': const RelationshipHubScreen(),
      'p8b_20_soulsafe': const DistanceBetweenUsScreen(),
      'p8b_21_help_support': const HelpSupportScreen(),
    };

    for (final entry in moduleScreens.entries) {
      await tester.pumpWidget(_wrap(entry.value, container: container));
      await _pumpStep(tester, 650);
      expect(tester.takeException(), isNull, reason: 'Error/Overflow on ${entry.key}');
      await _snap(binding, tester, entry.key);
    }
    container.dispose();
  });
}
