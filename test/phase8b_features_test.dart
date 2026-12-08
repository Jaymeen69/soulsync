import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:soulsync/core/theme/app_theme.dart';
import 'package:soulsync/features/chat/domain/models/chat_message.dart';
import 'package:soulsync/features/chat/presentation/screens/chat_screen.dart';
import 'package:soulsync/features/chat/presentation/widgets/love_effects_overlay.dart';
import 'package:soulsync/features/home/presentation/widgets/partner_connected_animation.dart';

Widget _wrap(
  Widget child, {
  ThemeMode mode = ThemeMode.dark,
  bool disableAnimations = false,
}) {
  return ProviderScope(
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          disableAnimations: disableAnimations,
        ),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Feature 1: PartnerConnectedAnimationDialog', () {
    testWidgets('renders partner names, tagline, and Skip closes dialog', (tester) async {
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                PartnerConnectedAnimationDialog.show(
                  context,
                  userName: 'Aarav',
                  partnerName: 'Diya',
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Two Hearts, One Connection.'), findsOneWidget);
      expect(find.text('Aarav'), findsOneWidget);
      expect(find.text('Diya'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);

      await tester.tap(find.text('Skip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Two Hearts, One Connection.'), findsNothing);
    });

    testWidgets('supports reduced-motion accessibility without throwing', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const PartnerConnectedAnimationDialog(
            userName: 'Aarav',
            partnerName: 'Diya',
          ),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Two Hearts, One Connection.'), findsOneWidget);
    });
  });

  group('Feature 3 & 4: ChatMessage model & Love Effects', () {
    test('kLoveEffectsCatalog has 18 effects with unique IDs', () {
      expect(kLoveEffectsCatalog.length, 18);
      final ids = kLoveEffectsCatalog.map((e) => e.id).toSet();
      expect(ids.length, 18);
      expect(findLoveEffect('rose_rain')?.name, 'Rose Rain');
      expect(findLoveEffect('nonexistent'), isNull);
    });

    test('ChatMessage parses effect_id and delivered status', () {
      final msg = ChatMessage.fromJson({
        'id': 'm1',
        'sender_id': 'u1',
        'couple_id': 'c1',
        'message_text': 'Missing you!',
        'message_type': 'love_effect',
        'effect_id': 'heart_rain',
        'delivered': true,
        'is_read': false,
        'created_at': '2026-12-08T10:00:00Z',
      });

      expect(msg.effectId, 'heart_rain');
      expect(msg.delivered, isTrue);
      expect(msg.isRead, isFalse);
      expect(msg.toJson()['effect_id'], 'heart_rain');
    });

    testWidgets('LoveEffectsOverlay shows effect, optional note, and Dismiss fires callback', (tester) async {
      var dismissed = false;
      final effect = findLoveEffect('rose_rain')!;

      await tester.pumpWidget(
        _wrap(
          LoveEffectsOverlay(
            effect: effect,
            messageText: 'For you!',
            onFinished: () => dismissed = true,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Rose Rain'), findsOneWidget);
      expect(find.text('For you!'), findsOneWidget);
      expect(find.text('Dismiss'), findsOneWidget);

      await tester.tap(find.text('Dismiss'));
      await tester.pump();
      expect(dismissed, isTrue);
    });

    testWidgets('LoveEffectsPickerSheet selects effect, previews, and sends with note', (tester) async {
      LoveEffectSpec? sentEffect;
      String? sentNote;

      await tester.pumpWidget(
        _wrap(
          LoveEffectsPickerSheet(
            onSend: (effect, note) {
              sentEffect = effect;
              sentNote = note;
            },
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Love Effects'), findsOneWidget);
      expect(find.text('Rose Rain'), findsOneWidget);
      expect(find.text('Preview'), findsOneWidget);

      // Select Teddy Hug
      await tester.tap(find.text('Teddy Hug'));
      await tester.pump();

      // Enter optional note
      await tester.enterText(find.byType(TextField), 'Warm hug!');
      await tester.pump();

      // Preview opens LoveEffectsOverlay
      await tester.tap(find.text('Preview'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Dismiss'), findsOneWidget);

      await tester.tap(find.text('Dismiss'));
      await tester.pump();

      // Send triggers callback
      await tester.tap(find.text('Send 🧸'));
      await tester.pump();

      expect(sentEffect?.id, 'teddy_hug');
      expect(sentNote, 'Warm hug!');
    });

    testWidgets('ChatScreen renders cleanly in dark mode', (tester) async {
      await tester.pumpWidget(_wrap(const ChatScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ChatScreen), findsOneWidget);
    });
  });
}
