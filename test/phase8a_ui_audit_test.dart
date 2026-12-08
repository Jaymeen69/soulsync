import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:soulsync/core/theme/app_theme.dart';
import 'package:soulsync/features/home/presentation/screens/home_screen.dart';
import 'package:soulsync/features/memories/presentation/screens/memories_screen.dart';
import 'package:soulsync/features/profile/presentation/screens/help_support_screen.dart';
import 'package:soulsync/features/profile/presentation/screens/profile_screen.dart';
import 'package:soulsync/features/together/presentation/screens/custom_quiz_screen.dart';
import 'package:soulsync/features/together/presentation/screens/game_arcade_screen.dart';
import 'package:soulsync/features/together/presentation/screens/relationship_hub_screen.dart';
import 'package:soulsync/features/together/presentation/screens/together_screen.dart';

Widget _wrapScreen(
  Widget child, {
  ThemeMode mode = ThemeMode.dark,
  Size size = const Size(360, 640),
  double textScale = 1.3,
}) {
  return ProviderScope(
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child,
      ),
    ),
  );
}

Future<void> _pumpAndDisposeCheck(WidgetTester tester, Widget screen, ThemeMode mode) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(_wrapScreen(screen, mode: mode));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));

  final err = tester.takeException();
  expect(err, isNull, reason: 'Unexpected render/overflow error in ${screen.runtimeType} ($mode): $err');

  // Dispose check for active tickers/timers
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Phase 8A UI Theme, Small-Viewport (360x640) & 1.3x Font Audit', () {
    final screens = <String, Widget Function()>{
      'HomeScreen': () => const HomeScreen(),
      'TogetherScreen': () => const TogetherScreen(),
      'CustomQuizScreen': () => const CustomQuizScreen(),
      'GameArcadeScreen': () => const GameArcadeScreen(),
      'MemoriesScreen': () => const MemoriesScreen(),
      'RelationshipHubScreen': () => const RelationshipHubScreen(),
      'HelpSupportScreen': () => const HelpSupportScreen(),
      'ProfileScreen': () => const ProfileScreen(),
    };

    for (final entry in screens.entries) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('${entry.key} renders cleanly in ${mode.name} at 360x640 (1.3x)', (tester) async {
          await _pumpAndDisposeCheck(tester, entry.value(), mode);
        });
      }
    }
  });
}
