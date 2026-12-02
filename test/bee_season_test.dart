import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spellbee/core/constants/theme.dart';
import 'package:spellbee/core/data/bee_season_pack.dart';
import 'package:spellbee/core/data/themed_word_packs.dart';
import 'package:spellbee/core/data/words_catalog.dart';
import 'package:spellbee/core/services/iap_service.dart';
import 'package:spellbee/core/services/storage_service.dart';
import 'package:spellbee/providers/providers.dart';
import 'package:spellbee/screens/bee_season_screen.dart';
import 'package:spellbee/screens/paywall_screen.dart';
import 'package:spellbee/screens/test_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final all = kBeeSeasonWords.values.expand((w) => w).toList();

  group('the words', () {
    test('there are 500, in grades 3 to 5, matching what the app promises', () {
      expect(all, hasLength(500));
      expect(kBeeSeasonWords.keys, [3, 4, 5]);
    });

    test('none repeats, here or anywhere else in the app', () {
      final texts = all.map((w) => w.text).toList();
      expect(texts.toSet(), hasLength(texts.length));
      final elsewhere = {
        for (final level in kWordsCatalog.values)
          for (final w in level) w.text.toLowerCase(),
        for (final pack in kThemedWordPacks)
          for (final w in pack.words) w.text.toLowerCase(),
      };
      expect(texts.toSet().intersection(elsewhere), isEmpty);
    });

    test('a definition never gives the word away, an example uses it once', () {
      for (final w in all) {
        expect(w.text, matches(RegExp(r'^[a-z]{4,14}$')), reason: w.text);
        expect(
          w.definition.toLowerCase().contains(w.text),
          isFalse,
          reason: '${w.text}: ${w.definition}',
        );
        expect(
          RegExp('\\b${w.text}\\b').allMatches(w.example.toLowerCase()).length,
          1,
          reason: '${w.text}: ${w.example}',
        );
      }
    });

    test('sets cover every word in order, ten at a time', () {
      for (final g in kBeeSeasonWords.keys) {
        final sets = beeSeasonSets(g);
        expect(sets.expand((s) => s).toList(), kBeeSeasonWords[g]);
        expect(sets.first, hasLength(kBeeSeasonSetSize));
        expect(sets.every((s) => s.isNotEmpty), isTrue);
      }
    });

    test('level picks the nearest grade', () {
      expect([1, 2, 3, 4, 5, 8].map(beeSeasonGradeForLevel), [
        3,
        3,
        3,
        4,
        5,
        5,
      ]);
    });
  });

  group('the screen', () {
    setUp(() {
      for (final channel in [
        'flutter_tts',
        'plugin.csdcorp.com/speech_to_text',
        'xyz.luan/audioplayers',
        'xyz.luan/audioplayers.global',
        'plugins.flutter.io/path_provider',
      ]) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              MethodChannel(channel),
              (_) async => null,
            );
      }
    });

    Future<void> open(WidgetTester tester, {required bool premium}) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          storageServiceProvider.overrideWithValue(
            StorageService(await SharedPreferences.getInstance()),
          ),
          iapServiceProvider.overrideWithValue(IapService()),
          isPremiumProvider.overrideWithValue(premium),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const BeeSeasonScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> tapSet(WidgetTester tester, int i) async {
      await tester.tap(find.byKey(Key('bee-season-set-$i')));
      for (var n = 0; n < 4; n++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> drain(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 13));
      }
    }

    testWidgets('the first set is open without Premium', (tester) async {
      await open(tester, premium: false);
      await tapSet(tester, 0);
      expect(find.byType(TestScreen), findsOneWidget);
      expect(find.byType(PaywallScreen), findsNothing);
      await drain(tester);
    });

    testWidgets('later sets lead to Premium, and say so', (tester) async {
      await open(tester, premium: false);
      expect(find.text('Premium'), findsWidgets);
      await tapSet(tester, 1);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(find.byType(TestScreen), findsNothing);
      await drain(tester);
    });

    testWidgets('Premium opens later sets', (tester) async {
      await open(tester, premium: true);
      expect(find.text('Premium'), findsNothing);
      await tapSet(tester, 1);
      expect(find.byType(TestScreen), findsOneWidget);
      await drain(tester);
    });

    testWidgets('another grade shows its own sets', (tester) async {
      await open(tester, premium: true);
      await tester.tap(find.byKey(const Key('bee-season-grade-5')));
      await tester.pump(const Duration(milliseconds: 300));
      await tapSet(tester, 0);
      expect(find.textContaining('Grade 5'), findsWidgets);
      await drain(tester);
    });
  });
}
