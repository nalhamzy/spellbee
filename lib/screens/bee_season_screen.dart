import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:spellbee/core/constants/theme.dart';
import 'package:spellbee/core/data/bee_season_pack.dart';
import 'package:spellbee/core/utils/responsive.dart';
import 'package:spellbee/providers/providers.dart';
import 'package:spellbee/screens/mock_bee_screen.dart';
import 'package:spellbee/screens/paywall_screen.dart';
import 'package:spellbee/screens/test_screen.dart';

/// Bee Season: 500 words for grades 3 to 5 in short sets. The first set of
/// every grade is open to everyone; Premium opens the rest.
class BeeSeasonScreen extends ConsumerStatefulWidget {
  const BeeSeasonScreen({super.key});

  @override
  ConsumerState<BeeSeasonScreen> createState() => _BeeSeasonScreenState();
}

class _BeeSeasonScreenState extends ConsumerState<BeeSeasonScreen> {
  late int _grade = beeSeasonGradeForLevel(ref.read(selectedLevelProvider));

  void _open(int index) {
    final open = beeSeasonSetIsOpen(
      index,
      premium: ref.read(isPremiumProvider),
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => open
            ? TestScreen(
                words: beeSeasonSets(_grade)[index],
                title: 'Grade $_grade · Set ${index + 1}',
              )
            : const PaywallScreen(source: PaywallSource.beeSeason),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final premium = ref.watch(isPremiumProvider);
    final sets = beeSeasonSets(_grade);
    return Scaffold(
      appBar: AppBar(title: const Text('Bee Season')),
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.pageGradient),
        child: SafeArea(
          child: ResponsiveContentBox(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                context.s(20),
                context.s(8),
                context.s(20),
                context.s(40),
              ),
              children: [
                Text(
                  'Words for your next spelling bee',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                SizedBox(height: context.s(6)),
                const Text(
                  'Short sets to hear, spell and review. Your device’s voice '
                  'reads the words, or a Studio voice with Premium.',
                  style: TextStyle(color: AppTheme.mute, fontSize: 13),
                ),
                SizedBox(height: context.s(14)),
                Row(
                  children: [
                    for (final g in kBeeSeasonWords.keys) ...[
                      Expanded(
                        child: ChoiceChip(
                          key: Key('bee-season-grade-$g'),
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(
                              'Grade $g',
                              textAlign: TextAlign.center,
                            ),
                          ),
                          showCheckmark: false,
                          selected: g == _grade,
                          onSelected: (_) => setState(() => _grade = g),
                        ),
                      ),
                      if (g != kBeeSeasonWords.keys.last)
                        SizedBox(width: context.s(8)),
                    ],
                  ],
                ),
                SizedBox(height: context.s(14)),
                MockBeeCard(grade: _grade),
                SizedBox(height: context.s(10)),
                for (var i = 0; i < sets.length; i++) ...[
                  _SetTile(
                    key: Key('bee-season-set-$i'),
                    number: i + 1,
                    count: sets[i].length,
                    open: beeSeasonSetIsOpen(i, premium: premium),
                    onTap: () => _open(i),
                  ),
                  SizedBox(height: context.s(10)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetTile extends StatelessWidget {
  final int number;
  final int count;
  final bool open;
  final VoidCallback onTap;

  const _SetTile({
    super.key,
    required this.number,
    required this.count,
    required this.open,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(context.s(20));
    return Semantics(
      button: true,
      label: 'Set $number, $count words${open ? '' : ', Premium'}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Ink(
            padding: EdgeInsets.all(context.s(16)),
            decoration: AppTheme.card(
              color: open ? AppTheme.surface : AppTheme.lilac,
              radius: context.s(20),
              shadow: false,
            ),
            child: Row(
              children: [
                Icon(
                  open ? Icons.play_circle_rounded : Icons.lock_rounded,
                  color: open ? AppTheme.sage : AppTheme.violet,
                ),
                SizedBox(width: context.s(12)),
                Expanded(
                  child: Text(
                    'Set $number',
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  open ? '$count words' : 'Premium',
                  style: const TextStyle(
                    color: AppTheme.mute,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
