import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:soulsync/core/theme/app_theme.dart';
import 'package:soulsync/features/auth/presentation/screens/email_verification_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/login_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/register_screen.dart';
import 'package:soulsync/features/auth/presentation/screens/welcome_screen.dart';
import 'package:soulsync/features/chat/presentation/screens/chat_screen.dart';
import 'package:soulsync/features/together/presentation/screens/custom_quiz_screen.dart';
import 'package:soulsync/features/together/presentation/screens/game_arcade_screen.dart';

Widget _wrap(Widget child, {ThemeMode mode = ThemeMode.dark, Size size = const Size(390, 844)}) {
  return ProviderScope(
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: child,
      ),
    ),
  );
}

Future<void> _advance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('SoulSync Intimate Luminescence Redesign Regression', () {
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      final label = mode == ThemeMode.dark ? 'Dark' : 'Light';

      testWidgets('WelcomeScreen renders branding & actions ($label)', (tester) async {
        await tester.pumpWidget(_wrap(const WelcomeScreen(), mode: mode));
        await _advance(tester);

        expect(find.text('SoulSync'), findsOneWidget);
        expect(find.text('Begin Our Journey'), findsOneWidget);
        expect(find.text('Already have an account? Sign In'), findsOneWidget);
        expect(find.text('Already invited? Enter Partner Code'), findsOneWidget);
      });

      testWidgets('OnboardingScreen navigates all 3 steps ($label)', (tester) async {
        await tester.pumpWidget(_wrap(const OnboardingScreen(), mode: mode));
        await _advance(tester);

        expect(find.text('Stay Connected'), findsOneWidget);
        expect(find.text('Next'), findsOneWidget);
        expect(find.text('Skip'), findsOneWidget);

        await tester.tap(find.text('Next'));
        await _advance(tester);
        expect(find.text('End-to-End Encrypted Sanctuary'), findsOneWidget);
        expect(find.text('Continue'), findsOneWidget);

        final continueBtn = find.text('Continue');
        await tester.ensureVisible(continueBtn);
        await tester.tap(continueBtn);
        await _advance(tester);
        expect(find.text('Pair Privately'), findsOneWidget);
        expect(find.text('Get Started'), findsOneWidget);
        expect(find.text('Enter Partner Code'), findsOneWidget);
      });

      testWidgets('LoginScreen fields, validation & Google Sign-In ($label)', (tester) async {
        await tester.pumpWidget(_wrap(const LoginScreen(), mode: mode));
        await _advance(tester);

        expect(find.text('Welcome Back'), findsOneWidget);
        expect(find.text('Email Address'), findsOneWidget);
        expect(find.text('Password'), findsOneWidget);
        expect(find.byIcon(Icons.dns_outlined), findsNothing);
        expect(find.text('Server Connection'), findsNothing);
        final signInBtn = find.textContaining('Sign In').first;
        expect(signInBtn, findsOneWidget);

        // Trigger validation without entering fields
        await tester.ensureVisible(signInBtn);
        await tester.tap(signInBtn);
        await _advance(tester);
        expect(find.textContaining('email', findRichText: true), findsWidgets);
      });

      testWidgets('RegisterScreen fields & no overflow ($label)', (tester) async {
        await tester.pumpWidget(_wrap(const RegisterScreen(), mode: mode));
        await _advance(tester);

        expect(find.byIcon(Icons.dns_outlined), findsNothing);
        expect(find.text('Server Connection'), findsNothing);

        expect(find.text('Create Account'), findsOneWidget);
        expect(find.text('Your Name'), findsOneWidget);
        expect(find.text("Partner's Name (Optional)"), findsOneWidget);
        expect(find.text('Email Address'), findsOneWidget);
        expect(find.text('Password'), findsOneWidget);
        expect(find.text('Confirm Password'), findsOneWidget);
      });

      testWidgets('EmailVerificationScreen small-screen & OTP controls ($label)', (tester) async {
        await tester.pumpWidget(
          _wrap(
            const EmailVerificationScreen(email: 'tester@example.com'),
            mode: mode,
            size: const Size(360, 640),
          ),
        );
        await _advance(tester);

        expect(find.textContaining('Verify Your Email'), findsOneWidget);
        expect(find.textContaining('tester@example.com', findRichText: true), findsOneWidget);
        expect(find.byType(TextField), findsNWidgets(6));
      });

      testWidgets('ForgotPasswordScreen step 1 fields & validation ($label)', (tester) async {
        await tester.pumpWidget(_wrap(const ForgotPasswordScreen(), mode: mode));
        await _advance(tester);

        expect(find.textContaining('Reset Password'), findsOneWidget);
        expect(find.text('Registered Email'), findsOneWidget);
      });

      testWidgets('ChatScreen composer, call actions & empty state ($label)', (tester) async {
        await tester.pumpWidget(_wrap(const ChatScreen(), mode: mode));
        await _advance(tester);

        expect(find.byIcon(Icons.call_rounded), findsOneWidget);
        expect(find.byIcon(Icons.videocam_rounded), findsOneWidget);
        expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
        expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      });

      testWidgets('CustomQuizScreen & GameArcadeScreen render cleanly ($label)', (tester) async {
        await tester.pumpWidget(_wrap(const CustomQuizScreen(), mode: mode));
        await _advance(tester);
        expect(find.text('Custom Couple Quizzes'), findsOneWidget);

        await tester.pumpWidget(_wrap(const GameArcadeScreen(), mode: mode));
        await _advance(tester);
        expect(find.text('SoulSync Game Arcade'), findsOneWidget);
      });
    }
  });
}
