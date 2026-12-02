import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spellbee/core/constants/theme.dart';
import 'package:spellbee/core/data/bee_season_pack.dart';
import 'package:spellbee/core/data/mock_bee.dart';
import 'package:spellbee/core/services/iap_service.dart';
import 'package:spellbee/core/services/storage_service.dart';
import 'package:spellbee/providers/providers.dart';
import 'package:spellbee/screens/bee_season_screen.dart';
import 'package:spellbee/screens/mock_bee_screen.dart';
import 'package:spellbee/screens/paywall_screen.dart';
import 'package:spellbee/screens/test_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the words', () {
    test('25 different words of the grade, shorter before longer', () {
      for (final grade in kBeeSeasonWords.keys) {
        for (var seed = 0; seed < 20; seed++) {
          final words = mockBeeWords(grade, random: Random(seed));
          expect(words, hasLength(kMockBeeLength));
          expect(words.toSet(), hasLength(kMockBeeLength));
          expect(kBeeSeasonWords[grade], containsAll(words));
          double mean(Iterable<int> n) => n.reduce((a, b) => a + b) / n.length;
          final lengths = words.map((w) => w.text.length).toList();
          expect(mean(lengths.take(5)), lessThan(mean(lengths.skip(20))));
        }
      }
    });

    test('two bees differ, and an unknown grade is empty', () {
      expect(
        mockBeeWords(4, random: Random(1)),
        isNot(mockBeeWords(4, random: Random(2))),
      );
      expect(mockBeeWords(9), isEmpty);
    });
  });

  group('playing', () {
    late ProviderContainer c;
    late StorageService storage;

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
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      storage = StorageService(await SharedPreferences.getInstance());
      c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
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

    Future<void> settle(WidgetTester tester) async {
      for (var n = 0; n < 6; n++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> drain(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 13));
      }
    }

    Future<void> start(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('mock-bee')));
      await settle(tester);
    }

    TestScreen bee(WidgetTester tester) =>
        tester.widget<TestScreen>(find.byType(TestScreen));

    Future<void> spell(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.tap(find.text('Check my spelling'));
      await settle(tester);
    }

    Future<void> miss(WidgetTester tester) async {
      await spell(tester, 'zzz');
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Try this word again'), findsNothing);
      await tester.tap(find.byKey(const Key('mock-bee-end')));
      await drain(tester);
    }

    testWidgets('one miss ends it, and the run and the word are shown', (
      tester,
    ) async {
      await open(tester, premium: false);
      await start(tester);
      final words = bee(tester).words;
      expect(bee(tester).mockBeeGrade, 3);
      expect(find.byTooltip('Hint'), findsNothing);
      expect(find.text('Type'), findsNothing, reason: 'typing only');
      expect(find.textContaining('one miss ends the bee'), findsOneWidget);

      await spell(tester, words[0].text);
      await tester.tap(find.text('Next word'));
      await settle(tester);
      await spell(tester, words[1].text.toUpperCase());
      await tester.tap(find.text('Next word'));
      await settle(tester);
      await miss(tester);

      expect(find.byType(MockBeeResultScreen), findsOneWidget);
      expect(find.text('2 words in a row'), findsOneWidget);
      expect(find.text('New best for grade 3'), findsOneWidget);
      expect(find.textContaining(words[2].text), findsWidgets);
      expect(storage.loadMockBeeBest(), {3: 2});
      expect(
        c.read(playerStatsProvider).totalWordsAsked,
        3,
        reason: 'unasked words do not count',
      );
      await drain(tester);
    });

    testWidgets('giving up ends it and keeps no best', (tester) async {
      await open(tester, premium: true);
      await start(tester);
      await tester.tap(find.text('Give up'));
      await drain(tester);
      expect(find.byType(MockBeeResultScreen), findsOneWidget);
      expect(find.textContaining('Best for grade'), findsNothing);
      expect(storage.loadMockBeeBest(), isEmpty);
      await drain(tester);
    });

    testWidgets('free: one a day, then Premium is offered', (tester) async {
      await open(tester, premium: false);
      await start(tester);
      await spell(tester, bee(tester).words.first.text);
      await tester.tap(find.text('Next word'));
      await settle(tester);
      await miss(tester);
      expect(find.text('Your next free bee opens tomorrow.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('mock-bee-again')));
      await settle(tester);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(
        find.text('Unlimited mock bees for grades 3, 4 and 5.'),
        findsOneWidget,
      );
      await drain(tester);
    });

    testWidgets('a first-word miss does not use up the free bee', (
      tester,
    ) async {
      await open(tester, premium: false);
      await start(tester);
      await miss(tester);
      expect(find.text('Another bee'), findsOneWidget);
      await tester.tap(find.byKey(const Key('mock-bee-again')));
      await settle(tester);
      expect(find.byType(TestScreen), findsOneWidget);
      expect(find.byType(PaywallScreen), findsNothing);
      await drain(tester);
    });

    testWidgets('Premium plays again straight away', (tester) async {
      await open(tester, premium: true);
      await start(tester);
      await tester.tap(find.text('Give up'));
      await drain(tester);
      await tester.tap(find.byKey(const Key('mock-bee-again')));
      await settle(tester);
      expect(find.byType(TestScreen), findsOneWidget);
      expect(find.byType(PaywallScreen), findsNothing);
      await drain(tester);
    });

    testWidgets('spelling all 25 wins the bee', (tester) async {
      await open(tester, premium: true);
      await start(tester);
      final words = bee(tester).words;
      for (var i = 0; i < words.length; i++) {
        await spell(tester, words[i].text);
        await tester.tap(
          find.text(i == words.length - 1 ? 'Finish' : 'Next word'),
        );
        await settle(tester);
      }
      await drain(tester);
      expect(find.text('You won the bee!'), findsOneWidget);
      expect(storage.loadMockBeeBest(), {3: kMockBeeLength});
      await drain(tester);
    });

    testWidgets('a grade 5 best shows on the grade 5 card only', (
      tester,
    ) async {
      await open(tester, premium: true);
      await c.read(mockBeeBestProvider.notifier).record(5, 7);
      await tester.tap(find.byKey(const Key('bee-season-grade-5')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Your best in grade 5: 7 in a row'), findsOneWidget);
      await tester.tap(find.byKey(const Key('bee-season-grade-4')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Your best'), findsNothing);
    });

    testWidgets('a normal round still has hints, modes and second tries', (
      tester,
    ) async {
      await open(tester, premium: false);
      await tester.tap(find.byKey(const Key('bee-season-set-0')));
      await settle(tester);
      expect(find.byTooltip('Hint'), findsOneWidget);
      expect(find.text('Type'), findsOneWidget);
      await spell(tester, 'zzz');
      expect(find.text('Try again'), findsOneWidget);
      await drain(tester);
    });
  });
}
