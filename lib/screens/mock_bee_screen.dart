import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:spellbee/core/constants/theme.dart';
import 'package:spellbee/core/data/mock_bee.dart';
import 'package:spellbee/core/models/test_result.dart';
import 'package:spellbee/core/models/word.dart';
import 'package:spellbee/core/utils/responsive.dart';
import 'package:spellbee/providers/providers.dart';
import 'package:spellbee/screens/paywall_screen.dart';
import 'package:spellbee/screens/test_screen.dart';

/// Starts a mock bee, or shows Premium when today's free bee is used. The
/// free bee is used up by the first correct word, so a first-word miss is free.
/// [replace] swaps the current page (used by "Another bee").
Future<void> startMockBee(
  BuildContext context,
  WidgetRef ref,
  int grade, {
  bool replace = false,
}) async {
  final premium = ref.read(isPremiumProvider);
  final navigator = Navigator.of(context);
  if (!premium && ref.read(mockBeesTodayProvider) >= kFreeMockBeesPerDay) {
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => const PaywallScreen(source: PaywallSource.mockBee),
      ),
    );
    return;
  }
  final route = MaterialPageRoute<void>(
    builder: (_) => TestScreen(
      words: mockBeeWords(grade),
      title: 'Grade $grade mock bee',
      mockBeeGrade: grade,
    ),
  );
  if (!navigator.mounted) return;
  if (replace) {
    await navigator.pushReplacement(route);
  } else {
    await navigator.push(route);
  }
}

/// The door to the mock bee, on the Bee Season page.
class MockBeeCard extends ConsumerWidget {
  final int grade;
  const MockBeeCard({super.key, required this.grade});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final premium = ref.watch(isPremiumProvider);
    final used = ref.watch(mockBeesTodayProvider);
    final best = ref.watch(mockBeeBestProvider)[grade] ?? 0;
    final open = premium || used < kFreeMockBeesPerDay;
    final radius = BorderRadius.circular(context.s(20));
    final status = !open
        ? 'Today’s free bee is done. Premium has more.'
        : best > 0
        ? 'Your best in grade $grade: $best in a row'
        : premium
        ? 'One miss ends the bee'
        : 'One miss ends the bee. One free bee a day.';
    return Semantics(
      button: true,
      label: 'Mock bee, grade $grade. $status',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          key: const Key('mock-bee'),
          borderRadius: radius,
          onTap: () => startMockBee(context, ref, grade),
          child: Ink(
            padding: EdgeInsets.all(context.s(16)),
            decoration: AppTheme.card(
              color: open ? AppTheme.surface2 : AppTheme.lilac,
              radius: context.s(20),
              shadow: false,
            ),
            child: Row(
              children: [
                Icon(
                  open ? Icons.emoji_events_rounded : Icons.lock_rounded,
                  color: open ? AppTheme.honeyDark : AppTheme.violet,
                  size: context.s(34),
                ),
                SizedBox(width: context.s(12)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Mock bee',
                        style: TextStyle(
                          color: AppTheme.ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        status,
                        style: const TextStyle(
                          color: AppTheme.mute,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppTheme.mute),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How the bee went: the run, the best run for the grade, the missed word.
class MockBeeResultScreen extends ConsumerWidget {
  final int grade;
  final TestResult result;

  /// The best run before this bee, so a new record can be named.
  final int previousBest;

  const MockBeeResultScreen({
    super.key,
    required this.grade,
    required this.result,
    required this.previousBest,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = result.correct;
    final won = run >= kMockBeeLength;
    final record = run > previousBest;
    final missed = result.items.where((i) => !i.isCorrect).firstOrNull;
    final premium = ref.watch(isPremiumProvider);
    final used = ref.watch(mockBeesTodayProvider);
    final open = premium || used < kFreeMockBeesPerDay;
    return Scaffold(
      appBar: AppBar(title: Text('Grade $grade mock bee')),
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.pageGradient),
        child: SafeArea(
          child: ResponsiveContentBox(
            child: ListView(
              padding: EdgeInsets.all(context.s(20)),
              children: [
                Container(
                  padding: EdgeInsets.all(context.s(22)),
                  decoration: AppTheme.card(
                    radius: context.s(28),
                    shadow: false,
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.emoji_events_rounded,
                        size: context.s(58),
                        color: AppTheme.honeyDark,
                      ),
                      SizedBox(height: context.s(8)),
                      Text(
                        won ? 'You won the bee!' : _headline(run),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      SizedBox(height: context.s(6)),
                      if (record || previousBest > 0)
                        Text(
                          record
                              ? 'New best for grade $grade'
                              : 'Best for grade $grade: $previousBest in a row',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppTheme.mute),
                        ),
                    ],
                  ),
                ),
                if (missed != null) ...[
                  SizedBox(height: context.s(14)),
                  Container(
                    padding: EdgeInsets.all(context.s(16)),
                    decoration: AppTheme.card(
                      color: AppTheme.rose,
                      radius: context.s(20),
                      shadow: false,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'The word was “${missed.target}”',
                          style: const TextStyle(
                            color: AppTheme.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (missed.submitted.isNotEmpty)
                          Text(
                            'You spelled: ${missed.submitted}',
                            style: const TextStyle(color: AppTheme.ink),
                          ),
                        SizedBox(height: context.s(4)),
                        Text(
                          missed.definition,
                          style: const TextStyle(
                            color: AppTheme.mute,
                            fontSize: 13,
                          ),
                        ),
                        SizedBox(height: context.s(6)),
                        TextButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TestScreen(
                                words: [
                                  Word(
                                    missed.target,
                                    missed.definition,
                                    missed.example,
                                  ),
                                ],
                                title: 'Practise the word',
                                kind: RoundKind.focus,
                                immediateReview: true,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Practise this word'),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: context.s(18)),
                SizedBox(
                  height: context.s(56),
                  child: FilledButton.icon(
                    key: const Key('mock-bee-again'),
                    onPressed: () =>
                        startMockBee(context, ref, grade, replace: open),
                    icon: Icon(
                      open ? Icons.replay_rounded : Icons.lock_rounded,
                    ),
                    label: Text(open ? 'Another bee' : 'More bees in Premium'),
                  ),
                ),
                if (!open)
                  Padding(
                    padding: EdgeInsets.only(top: context.s(8)),
                    child: const Text(
                      'Your next free bee opens tomorrow.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.mute, fontSize: 13),
                    ),
                  ),
                SizedBox(height: context.s(6)),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Back to Bee Season'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _headline(int run) => switch (run) {
    0 => 'A tricky start. Try again!',
    1 => '1 word spelled',
    _ => '$run words in a row',
  };
}
