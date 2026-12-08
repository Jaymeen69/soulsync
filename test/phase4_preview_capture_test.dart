import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soulsync/core/theme/app_theme.dart';
import 'package:soulsync/features/together/presentation/screens/custom_quiz_screen.dart';
import 'package:soulsync/features/together/presentation/screens/game_arcade_screen.dart';

Future<void> _capturePng(WidgetTester tester, GlobalKey key, String path) async {
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData != null) {
      await File(path).writeAsBytes(byteData.buffer.asUint8List());
    }
  });
}

void main() {
  const outDir = '/Users/hiteshprajapati/.gemini/antigravity/brain/93f5007f-384f-4291-8484-ad3b347dc2db/scratch';

  testWidgets('Render & capture Phase 4 Arcade & Quiz UI previews (Dark & Light)', (tester) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final key1 = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          home: RepaintBoundary(
            key: key1,
            child: ArcadeSessionScreen(
              initialSession: {
                'id': 'preview_ludo',
                'game_type': 'ludo',
                'status': 'active',
                'version': 4,
                'player1_id': 'u1',
                'player2_id': 'u2',
                'state': {
                  'turn': 'u1',
                  'dice': 6,
                  'awaiting_move': true,
                  'last_event': 'Rolled 6! Choose a token.',
                  'tokens': {
                    'u1': [0, 8, -1, -1],
                    'u2': [26, -1, -1, -1],
                  },
                  'steps': {
                    'u1': [0, 8, -1, -1],
                    'u2': [0, -1, -1, -1],
                  },
                },
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await _capturePng(tester, key1, '$outDir/preview_ludo_dark.png');
    expect(tester.takeException(), isNull);

    final key2 = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: RepaintBoundary(
            key: key2,
            child: ArcadeSessionScreen(
              initialSession: {
                'id': 'preview_jigsaw',
                'game_type': 'jigsaw_puzzle',
                'status': 'active',
                'version': 3,
                'player1_id': 'u1',
                'player2_id': 'u2',
                'state': {
                  'grid_size': 3,
                  'placed': [true, true, false, true, false, false, false, false, false],
                  'shuffled_order': [2, 4, 5, 6, 7, 8, 0, 1, 3],
                  'completion_pct': 33,
                  'contributions': {'u1': 2, 'u2': 1},
                  'turn': 'both',
                },
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await _capturePng(tester, key2, '$outDir/preview_jigsaw_light.png');
    expect(tester.takeException(), isNull);

    final key3 = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: RepaintBoundary(
            key: key3,
            child: ArcadeSessionScreen(
              initialSession: {
                'id': 'preview_draw',
                'game_type': 'draw_and_guess',
                'status': 'active',
                'version': 2,
                'player1_id': 'u1',
                'player2_id': 'u2',
                'state': {
                  'drawer': '',
                  'guesser': 'u2',
                  'has_word': true,
                  'hint': 'Romantic symbol',
                  'strokes': [
                    {
                      'points': [
                        {'x': 0.3, 'y': 0.4},
                        {'x': 0.5, 'y': 0.25},
                        {'x': 0.7, 'y': 0.4},
                        {'x': 0.5, 'y': 0.75},
                        {'x': 0.3, 'y': 0.4},
                      ],
                      'color': 0xFFE91E63,
                      'width': 6.0,
                    }
                  ],
                  'guesses': [
                    {'user_id': 'u2', 'text': 'Rose'}
                  ],
                  'scores': {'u1': 1, 'u2': 0},
                  'round': 1,
                  'round_duration_sec': 90,
                  'turn': '',
                },
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await _capturePng(tester, key3, '$outDir/preview_draw_light.png');
    expect(tester.takeException(), isNull);

    final key4 = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          home: RepaintBoundary(key: key4, child: const CustomQuizScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await _capturePng(tester, key4, '$outDir/preview_quiz_dark.png');
    expect(tester.takeException(), isNull);
  });
}
