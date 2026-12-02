import 'dart:math' as math;

import 'package:spellbee/core/data/bee_season_pack.dart';
import 'package:spellbee/core/models/word.dart';

/// Words in one mock bee. Spelling all of them wins it.
const kMockBeeLength = 25;

/// A bee that gets harder: shorter words first, longer ones last, drawn at
/// random so two bees in a row are not the same.
List<Word> mockBeeWords(int grade, {math.Random? random}) {
  final rng = random ?? math.Random();
  final byLength = [...?kBeeSeasonWords[grade]]
    ..sort((a, b) {
      final c = a.text.length.compareTo(b.text.length);
      return c != 0 ? c : a.text.compareTo(b.text);
    });
  if (byLength.length <= kMockBeeLength) return byLength;
  const tiers = 5;
  const perTier = kMockBeeLength ~/ tiers;
  final words = <Word>[];
  for (var t = 0; t < tiers; t++) {
    final from = byLength.length * t ~/ tiers;
    final to = byLength.length * (t + 1) ~/ tiers;
    final tier = byLength.sublist(from, to)..shuffle(rng);
    words.addAll(tier.take(perTier));
  }
  return words;
}
