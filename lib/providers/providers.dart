import 'dart:async';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:spellbee/core/data/word_facts.dart';
import 'package:spellbee/core/data/words_catalog.dart';
import 'package:spellbee/core/models/player_stats.dart';
import 'package:spellbee/core/models/learning_history.dart';
import 'package:spellbee/core/models/premium_state.dart';
import 'package:spellbee/core/models/progression.dart';
import 'package:spellbee/core/models/test_result.dart';
import 'package:spellbee/core/models/word.dart';
import 'package:spellbee/core/models/word_list.dart';
import 'package:spellbee/core/services/ai_word_generator.dart';
import 'package:spellbee/core/services/daily_reminder.dart';
import 'package:spellbee/core/services/event_logger.dart';
import 'package:spellbee/core/services/iap_service.dart';
import 'package:spellbee/core/services/promo_config.dart';
import 'package:spellbee/core/services/results_offer.dart';
import 'package:spellbee/core/services/review_prompt.dart';
import 'package:spellbee/core/services/storage_service.dart';
import 'package:spellbee/core/services/stt_service.dart';
import 'package:spellbee/core/services/tts_service.dart';
import 'package:spellbee/core/utils/day_key.dart';
export 'package:spellbee/core/services/openai_tts_service.dart'
    show OpenAiTtsService;
export 'package:spellbee/core/services/tts_service.dart'
    show
        StudioVoiceOption,
        VoiceQuality,
        VoiceQualityLabel,
        VoiceSpeed,
        kOpenAiStudioVoices;

// ─── Service providers (overridden in main.dart) ───────────────────────

final storageServiceProvider = Provider<StorageService>((ref) {
  throw UnimplementedError('Override storageServiceProvider in main.dart');
});

final iapServiceProvider = Provider<IapService>((ref) {
  throw UnimplementedError('Override iapServiceProvider in main.dart');
});

final ttsServiceProvider = Provider<TtsService>((ref) {
  final s = TtsService();
  final storage = ref.read(storageServiceProvider);
  final idx = storage.getVoiceSpeedIndex();
  s.setSpeed(VoiceSpeed.values[idx.clamp(0, VoiceSpeed.values.length - 1)]);
  s.setQuality(ref.read(voiceQualityProvider));
  s.setOpenAiVoice(storage.getOpenAiVoice());
  ref.listen<VoiceSpeed>(voiceSpeedProvider, (_, next) => s.setSpeed(next));
  ref.listen<VoiceQuality>(
    voiceQualityProvider,
    (_, next) => s.setQuality(next),
  );
  ref.listen<String>(openAiVoiceProvider, (_, next) => s.setOpenAiVoice(next));
  ref.onDispose(s.dispose);
  return s;
});

final voiceSpeedProvider = NotifierProvider<VoiceSpeedNotifier, VoiceSpeed>(
  VoiceSpeedNotifier.new,
);

class VoiceSpeedNotifier extends Notifier<VoiceSpeed> {
  @override
  VoiceSpeed build() {
    final idx = ref.read(storageServiceProvider).getVoiceSpeedIndex();
    return VoiceSpeed.values[idx.clamp(0, VoiceSpeed.values.length - 1)];
  }

  Future<void> set(VoiceSpeed s) async {
    state = s;
    await ref.read(storageServiceProvider).setVoiceSpeedIndex(s.index);
  }
}

final voiceQualityProvider =
    NotifierProvider<VoiceQualityNotifier, VoiceQuality>(
      VoiceQualityNotifier.new,
    );

class VoiceQualityNotifier extends Notifier<VoiceQuality> {
  @override
  VoiceQuality build() {
    final idx = ref
        .read(storageServiceProvider)
        .getVoiceQualityIndex(premium: ref.watch(isPremiumProvider));
    return VoiceQuality.values[idx.clamp(0, VoiceQuality.values.length - 1)];
  }

  Future<void> set(VoiceQuality quality) async {
    state = quality;
    await ref.read(storageServiceProvider).setVoiceQualityIndex(quality.index);
  }
}

final openAiVoiceProvider = NotifierProvider<OpenAiVoiceNotifier, String>(
  OpenAiVoiceNotifier.new,
);

class OpenAiVoiceNotifier extends Notifier<String> {
  @override
  String build() => ref.read(storageServiceProvider).getOpenAiVoice();

  Future<void> set(String voice) async {
    state = voice;
    await ref.read(storageServiceProvider).setOpenAiVoice(voice);
  }
}

final sttServiceProvider = Provider<SttService>((ref) {
  final s = SttService();
  ref.onDispose(s.dispose);
  return s;
});

final aiGeneratorProvider = Provider<AiWordGenerator>(
  (ref) => AiWordGenerator(),
);

// ─── Tabs ───────────────────────────────────────────────────────────────

enum AppTab { home, practice, lists, stats, settings }

final tabProvider = NotifierProvider<TabNotifier, AppTab>(TabNotifier.new);

class TabNotifier extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.home;
  void go(AppTab t) => state = t;
}

// ─── Daily word ─────────────────────────────────────────────────────────

/// Today's local day key (see core/utils/day_key.dart), refreshed when the
/// app returns to the foreground (see the lifecycle observer in app.dart).
/// Kids' tablets keep apps resident for days; without this tick the daily
/// word, its "done" flag, and the AI credit were all frozen at whatever day
/// the process started. Every daily roll-over uses this one local key.
final dayTickProvider = NotifierProvider<DayTickNotifier, int>(
  DayTickNotifier.new,
);

class DayTickNotifier extends Notifier<int> {
  @override
  int build() => _todayDayKey();

  /// Re-reads the clock; only changes state (and thus dependents) when the
  /// date actually rolled over.
  void refresh() {
    ref.invalidate(learningDayProvider);
    final today = _todayDayKey();
    if (today != state) state = today;
  }
}

/// A daily word at the learner's chosen difficulty. The daily reward remains
/// once per day even if the level changes, while beginners avoid advanced words.
final dailyWordProvider = Provider<Word>((ref) {
  final level = ref.watch(selectedLevelProvider);
  final words = kWordsCatalog[level] ?? kWordsCatalog[1]!;
  final epochDay = ref.watch(dayTickProvider);
  return words[epochDay % words.length];
});

/// Today's local calendar day key. Replaces the old UTC epoch day, which
/// rolled the daily word, streak and quests over mid-afternoon in the US and
/// mid-morning in Jakarta and Manila.
int _todayDayKey() => localDayKey();

/// True when the user has already completed today's daily word.
final dailyWordDoneProvider = Provider<bool>((ref) {
  final stats = ref.watch(playerStatsProvider);
  return stats.lastDailyEpochDay == ref.watch(dayTickProvider);
});

/// Today's "did you know?" line for the dashboard — same on every device.
final dailyFactProvider = Provider<String>(
  (ref) => dailyBeeFact(ref.watch(dayTickProvider)),
);

// ─── Progression: honey, ranks, quests, badges ──────────────────────────

final progressionProvider = NotifierProvider<ProgressionNotifier, Progression>(
  ProgressionNotifier.new,
);

/// The three quests for today, with their live progress.
final dailyQuestsProvider = Provider<List<QuestDef>>(
  (ref) => dailyQuestsFor(ref.watch(dayTickProvider)),
);

class ProgressionNotifier extends Notifier<Progression> {
  @override
  Progression build() {
    final today = ref.watch(dayTickProvider);
    return _rolled(ref.read(storageServiceProvider).loadProgression(), today);
  }

  /// Quest counters belong to one calendar day; anything older is wiped the
  /// first time the day is observed so a kid never wakes up to yesterday's
  /// half-done quests.
  static Progression _rolled(Progression p, int today) {
    if (p.questDay == today) return p;
    return p.copyWith(
      questDay: today,
      questProgress: const {},
      questsRewarded: const {},
    );
  }

  static const _honeyPerCorrect = 2;
  static const _honeyPerfectBonus = 5;
  static const _honeyDailyWord = 3;

  /// Apply a finished round. Must run AFTER playerStats and the daily-word
  /// callback so badge checks see the updated lifetime numbers.
  Future<ProgressionOutcome> recordRound(TestResult result) async {
    final stats = ref.read(playerStatsProvider);
    final before = state.rank;
    var p = _rolled(state, ref.read(dayTickProvider));

    var honey = result.correct * _honeyPerCorrect;
    if (result.isPerfect) honey += _honeyPerfectBonus;
    if (result.kind == RoundKind.daily && result.correct == result.total) {
      honey += _honeyDailyWord;
    }

    final progress = Map<String, int>.from(p.questProgress);
    void bump(QuestType t, int by) {
      if (by <= 0) return;
      progress[t.name] = (progress[t.name] ?? 0) + by;
    }

    void high(QuestType t, int value) {
      if (value > (progress[t.name] ?? 0)) progress[t.name] = value;
    }

    bump(QuestType.correctWords, result.correct);
    bump(QuestType.finishTests, 1);
    if (result.isPerfect) bump(QuestType.perfectTest, 1);
    high(QuestType.streakInTest, result.longestStreak);
    bump(QuestType.useMic, result.micCorrect);
    bump(QuestType.useTiles, result.tilesCorrect);
    if (result.kind == RoundKind.daily && result.correct == result.total) {
      bump(QuestType.dailyWord, 1);
    }

    p = p.copyWith(
      questProgress: progress,
      totalMicWords: p.totalMicWords + result.micCorrect,
      totalTilesWords: p.totalTilesWords + result.tilesCorrect,
    );

    // Quest rewards.
    final rewarded = Set<String>.from(p.questsRewarded);
    final completed = <QuestDef>[];
    var bonusCredits = 0;
    for (final q in ref.read(dailyQuestsProvider)) {
      if (rewarded.contains(q.id) || !p.isComplete(q)) continue;
      rewarded.add(q.id);
      completed.add(q);
      honey += q.rewardHoney;
      if (q.bonusCredit) bonusCredits++;
    }
    var masterDays = p.questMasterDays;
    if (completed.isNotEmpty &&
        ref.read(dailyQuestsProvider).every((q) => rewarded.contains(q.id))) {
      masterDays++;
    }
    p = p.copyWith(
      honey: p.honey + honey,
      questsRewarded: rewarded,
      questMasterDays: masterDays,
    );

    // Badges.
    final newBadges = <BadgeDef>[];
    final badges = Map<String, int>.from(p.badges);
    void award(String id, bool condition) {
      if (!condition || badges.containsKey(id)) return;
      final def = badgeById(id);
      if (def == null) return;
      badges[id] = DateTime.now().millisecondsSinceEpoch;
      newBadges.add(def);
    }

    award('first_test', stats.totalTests >= 1);
    award('perfect_test', result.isPerfect && result.total >= 3);
    award('streak_10', result.longestStreak >= 10 || stats.bestStreak >= 10);
    award('daily_3', stats.dailyStreak >= 3);
    award('daily_7', stats.dailyStreak >= 7);
    award('daily_30', stats.dailyStreak >= 30);
    award('words_100', stats.totalWordsCorrect >= 100);
    award('words_500', stats.totalWordsCorrect >= 500);
    award('words_1000', stats.totalWordsCorrect >= 1000);
    award('mic_first', p.totalMicWords >= 1);
    award('tiles_first', p.totalTilesWords >= 1);
    award('quests_day', masterDays >= 1);
    award('rank_worker', p.rank.index >= 2);
    award('rank_queen', p.rank.index >= 7);
    award(
      'champion_perfect',
      result.isPerfect && result.level == 8 && result.total >= 5,
    );
    p = p.copyWith(badges: badges);

    state = p;
    await ref.read(storageServiceProvider).saveProgression(p);
    if (bonusCredits > 0) {
      await ref.read(aiCreditsProvider.notifier).grant(bonusCredits);
    }
    return ProgressionOutcome(
      honeyEarned: honey,
      newBadges: newBadges,
      questsCompleted: completed,
      rankBefore: before,
      rankAfter: p.rank,
      bonusCredits: bonusCredits,
    );
  }

  /// A fact was opened (reveal card or dashboard). Small honey, counts
  /// toward the facts quest and the Curious Bee badge.
  Future<ProgressionOutcome> recordFactRead() async {
    final before = state.rank;
    var p = _rolled(state, ref.read(dayTickProvider));
    final progress = Map<String, int>.from(p.questProgress);
    progress[QuestType.readFacts.name] =
        (progress[QuestType.readFacts.name] ?? 0) + 1;
    var honey = 1;
    p = p.copyWith(questProgress: progress, factsRead: p.factsRead + 1);

    final rewarded = Set<String>.from(p.questsRewarded);
    final completed = <QuestDef>[];
    var bonusCredits = 0;
    for (final q in ref.read(dailyQuestsProvider)) {
      if (rewarded.contains(q.id) || !p.isComplete(q)) continue;
      rewarded.add(q.id);
      completed.add(q);
      honey += q.rewardHoney;
      if (q.bonusCredit) bonusCredits++;
    }
    var masterDays = p.questMasterDays;
    if (completed.isNotEmpty &&
        ref.read(dailyQuestsProvider).every((q) => rewarded.contains(q.id))) {
      masterDays++;
    }
    final badges = Map<String, int>.from(p.badges);
    final newBadges = <BadgeDef>[];
    if (p.factsRead >= 10 && !badges.containsKey('facts_10')) {
      badges['facts_10'] = DateTime.now().millisecondsSinceEpoch;
      newBadges.add(badgeById('facts_10')!);
    }
    if (masterDays >= 1 && !badges.containsKey('quests_day')) {
      badges['quests_day'] = DateTime.now().millisecondsSinceEpoch;
      newBadges.add(badgeById('quests_day')!);
    }
    p = p.copyWith(
      honey: p.honey + honey,
      questsRewarded: rewarded,
      questMasterDays: masterDays,
      badges: badges,
    );
    state = p;
    await ref.read(storageServiceProvider).saveProgression(p);
    if (bonusCredits > 0) {
      await ref.read(aiCreditsProvider.notifier).grant(bonusCredits);
    }
    return ProgressionOutcome(
      honeyEarned: honey,
      newBadges: newBadges,
      questsCompleted: completed,
      rankBefore: before,
      rankAfter: p.rank,
      bonusCredits: bonusCredits,
    );
  }
}

// ─── Number Bee free-tier cap ───────────────────────────────────────────

/// Math Bee rounds played today. Free tier gets [kFreeMathRoundsPerDay];
/// "Say the number" is never capped — counting is core learning.
const kFreeMathRoundsPerDay = 1;

final mathRoundsTodayProvider = NotifierProvider<MathRoundsTodayNotifier, int>(
  MathRoundsTodayNotifier.new,
);

class MathRoundsTodayNotifier extends Notifier<int> {
  static const _name = 'mathbee';

  @override
  int build() {
    ref.watch(dayTickProvider);
    return ref.read(storageServiceProvider).getDailyCount(_name);
  }

  Future<void> increment() async {
    state = state + 1;
    await ref.read(storageServiceProvider).setDailyCount(_name, state);
  }
}

// ─── Mock bee ───────────────────────────────────────────────────────────

/// Mock bees started today. Free tier gets [kFreeMockBeesPerDay].
const kFreeMockBeesPerDay = 1;

final mockBeesTodayProvider = NotifierProvider<MockBeesTodayNotifier, int>(
  MockBeesTodayNotifier.new,
);

class MockBeesTodayNotifier extends Notifier<int> {
  static const _name = 'mockbee';

  @override
  int build() {
    ref.watch(dayTickProvider);
    return ref.read(storageServiceProvider).getDailyCount(_name);
  }

  Future<void> increment() async {
    state = state + 1;
    await ref.read(storageServiceProvider).setDailyCount(_name, state);
  }
}

/// Longest run in a mock bee, per grade. On this device only.
final mockBeeBestProvider =
    NotifierProvider<MockBeeBestNotifier, Map<int, int>>(
      MockBeeBestNotifier.new,
    );

class MockBeeBestNotifier extends Notifier<Map<int, int>> {
  @override
  Map<int, int> build() => ref.read(storageServiceProvider).loadMockBeeBest();

  /// Keeps [run] if it beats the best for [grade]. Returns the old best.
  Future<int> record(int grade, int run) async {
    final before = state[grade] ?? 0;
    if (run > before) {
      state = {...state, grade: run};
      await ref.read(storageServiceProvider).saveMockBeeBest(state);
    }
    return before;
  }
}

// ─── Hands-free spell-aloud ─────────────────────────────────────────────

final autoListenProvider = NotifierProvider<AutoListenNotifier, bool>(
  AutoListenNotifier.new,
);

class AutoListenNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(storageServiceProvider).getAutoListen();

  Future<void> set(bool v) async {
    state = v;
    await ref.read(storageServiceProvider).setAutoListen(v);
  }
}

/// Review dates follow the learner's calendar and refresh on app resume.
final learningDayProvider = Provider<int>((ref) {
  return learningDay(DateTime.now());
});

final learningHistoryProvider =
    NotifierProvider<LearningHistoryNotifier, Map<String, WordReview>>(
      LearningHistoryNotifier.new,
    );

class LearningHistoryNotifier extends Notifier<Map<String, WordReview>> {
  @override
  Map<String, WordReview> build() =>
      ref.read(storageServiceProvider).loadLearning();

  Future<void> record(TestResult result) async {
    if (result.kind == RoundKind.numbers || result.kind == RoundKind.math) {
      return;
    }
    final next = Map<String, WordReview>.from(state);
    final day = learningDay(result.endedAt);
    for (final item in result.items) {
      final key = reviewKey(item.target, item.sourceListId);
      final previous =
          next[key] ??
          WordReview(
            word: Word(item.target, item.definition, item.example),
            sourceListId: item.sourceListId,
            lastDay: day,
            dueDay: day,
          );
      next[key] = previous.record(item, day);
    }
    await ref.read(storageServiceProvider).saveLearning(next);
    state = next;
  }
}

final todaysPracticeProvider = Provider<List<WordReview>>((ref) {
  return buildDailyPractice(
    history: ref.watch(learningHistoryProvider).values,
    levelWords: kWordsCatalog[ref.watch(selectedLevelProvider)] ?? [],
    day: ref.watch(learningDayProvider),
    limit: ref.watch(playerStatsProvider).totalTests == 0 ? 5 : 8,
  );
});

// ─── Player stats ───────────────────────────────────────────────────────

final playerStatsProvider = NotifierProvider<PlayerStatsNotifier, PlayerStats>(
  PlayerStatsNotifier.new,
);

class PlayerStatsNotifier extends Notifier<PlayerStats> {
  @override
  PlayerStats build() => ref.read(storageServiceProvider).loadStats();

  Future<void> recordTestComplete({
    required int asked,
    required int correct,
    required int longestStreak,
    Iterable<String> missedWords = const [],
    Iterable<String> masteredWords = const [],
    String? listId,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final bestStreak = longestStreak > state.bestStreak
        ? longestStreak
        : state.bestStreak;
    final missedCounts = Map<String, int>.from(state.missedWordCounts);
    for (final word in missedWords) {
      final key = word.toLowerCase().trim();
      if (key.isEmpty) continue;
      missedCounts[key] = (missedCounts[key] ?? 0) + 1;
    }
    for (final word in masteredWords) {
      final key = word.toLowerCase().trim();
      if (key.isEmpty || !missedCounts.containsKey(key)) continue;
      final next = missedCounts[key]! - 1;
      if (next <= 0) {
        missedCounts.remove(key);
      } else {
        missedCounts[key] = next;
      }
    }
    final listScores = Map<String, ListScoreSummary>.from(state.listScores);
    final trimmedListId = listId?.trim();
    if (trimmedListId != null && trimmedListId.isNotEmpty) {
      listScores[trimmedListId] =
          (listScores[trimmedListId] ?? const ListScoreSummary()).record(
            correct: correct,
            total: asked,
            playedAtEpochMs: now,
          );
    }
    state = state.copyWith(
      totalTests: state.totalTests + 1,
      totalWordsAsked: state.totalWordsAsked + asked,
      totalWordsCorrect: state.totalWordsCorrect + correct,
      bestStreak: bestStreak,
      currentStreak: correct == asked
          ? state.currentStreak + 1
          : 0, // reset streak if the test wasn't perfect
      lastPlayedEpochMs: now,
      missedWordCounts: missedCounts,
      listScores: listScores,
    );
    await ref.read(storageServiceProvider).saveStats(state);
  }

  /// Call when the user correctly spells today's daily word.
  Future<void> recordDailyWordComplete() async {
    final today = _todayDayKey();
    if (state.lastDailyEpochDay == today) return; // already counted

    final yesterday = today - 1;
    final newStreak = state.lastDailyEpochDay == yesterday
        ? state.dailyStreak + 1
        : 1; // streak broken — reset to 1

    state = state.copyWith(lastDailyEpochDay: today, dailyStreak: newStreak);
    await ref.read(storageServiceProvider).saveStats(state);
  }
}

// ─── Premium ────────────────────────────────────────────────────────────

final premiumProvider = NotifierProvider<PremiumNotifier, PremiumState>(
  PremiumNotifier.new,
);

class PremiumNotifier extends Notifier<PremiumState> {
  @override
  PremiumState build() {
    final premium = ref.read(storageServiceProvider).loadPremium();
    final expiry = premium.expiresAt;
    if (expiry != null && premium.isPremium) {
      final timer = Timer(
        expiry.difference(DateTime.now()),
        ref.invalidateSelf,
      );
      ref.onDispose(timer.cancel);
    }
    return premium;
  }

  Future<void> clear() async {
    state = const PremiumState();
    await ref.read(storageServiceProvider).savePremium(state);
  }
}

final isPremiumProvider = Provider<bool>((ref) {
  if (kForcePremiumUnlock) return true;
  return ref.watch(premiumProvider).isPremium;
});

/// Developer-only shortcut for testing Premium screens. kDebugMode is a
/// compile-time false in release and profile builds, so a stray
/// `--dart-define=FORCE_PREMIUM_UNLOCK=true` can never unlock a store build.
const kForcePremiumUnlock =
    kDebugMode && bool.fromEnvironment('FORCE_PREMIUM_UNLOCK');

/// Privacy-safe funnel counters; a no-op unless the build sets EVENTS_URL.
final eventLoggerProvider = Provider<EventLogger>(
  (ref) => EventLogger.fromEnvironment(),
);

// ─── Daily practice reminder (parent opt-in) ────────────────────────────

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalNotificationScheduler(),
);

final dailyReminderServiceProvider = Provider<DailyReminderService>(
  (ref) => DailyReminderService(
    ref.read(storageServiceProvider).preferences,
    ref.read(reminderSchedulerProvider),
  ),
);

final reminderSettingsProvider =
    NotifierProvider<ReminderSettingsNotifier, ReminderSettings>(
      ReminderSettingsNotifier.new,
    );

class ReminderSettingsNotifier extends Notifier<ReminderSettings> {
  DailyReminderService get _service => ref.read(dailyReminderServiceProvider);

  @override
  ReminderSettings build() => _service.settings;

  Future<ReminderChange> enable(int hour) async {
    final result = await _service.enable(hour);
    state = _service.settings;
    return result;
  }

  Future<ReminderChange> disable() async {
    final result = await _service.disable();
    state = _service.settings;
    return result;
  }
}

/// What happened this session that rules out a rating prompt.
final sessionSignalsProvider = Provider<SessionSignals>(
  (ref) => SessionSignals(),
);

final reviewPromptServiceProvider = Provider<ReviewPromptService>(
  (ref) => ReviewPromptService(
    ref.read(storageServiceProvider).preferences,
    signals: ref.read(sessionSignalsProvider),
  ),
);

/// The remote switch for the Whykeeper card: a validated store URL for this
/// platform, or null to hide the card. One-shot read (a static file, once a
/// day), so a FutureProvider is right here. Any failure means null.
final whykeeperPromoProvider = FutureProvider<String?>((ref) async {
  try {
    return await PromoConfigService(
      ref.read(storageServiceProvider).preferences,
    ).whykeeperUrl();
  } catch (_) {
    return null;
  }
});

final resultsOfferServiceProvider = Provider<ResultsOfferService>(
  (ref) => ResultsOfferService(ref.read(storageServiceProvider).preferences),
);

/// True while a store purchase is received but not yet confirmed by the
/// verification server. main() invalidates it whenever the markers change.
final pendingPurchaseProvider = Provider<bool>((ref) {
  try {
    return ref.read(iapServiceProvider).hasPendingVerification;
  } catch (_) {
    return false;
  }
});

/// Pause before the one automatic retry of an empty or failed product query.
@visibleForTesting
Duration iapProductsRetryDelay = const Duration(seconds: 2);

/// Store products for the paywall. Auto-disposed, so a transient store
/// failure is never cached for the process lifetime: closing and reopening
/// the paywall asks the store again. An empty or failed answer gets one
/// quiet retry (billing service still binding, network blip) before the
/// paywall shows "couldn't reach the store" with its manual Try again.
final iapProductsProvider = FutureProvider.autoDispose<List<IapProduct>>((
  ref,
) async {
  final iap = ref.read(iapServiceProvider);
  Future<List<IapProduct>> attempt() async {
    try {
      return await iap.loadProducts();
    } catch (_) {
      return const [];
    }
  }

  final products = await attempt();
  if (products.isNotEmpty || !ref.mounted) return products;
  await Future<void>.delayed(iapProductsRetryDelay);
  if (!ref.mounted) return const [];
  return attempt();
});

// ─── Custom word lists ──────────────────────────────────────────────────

final wordListsProvider = NotifierProvider<WordListsNotifier, List<WordList>>(
  WordListsNotifier.new,
);

class WordListsNotifier extends Notifier<List<WordList>> {
  @override
  List<WordList> build() => ref.read(storageServiceProvider).loadLists();

  Future<void> upsert(WordList list) async {
    final idx = state.indexWhere((l) => l.id == list.id);
    final next = [...state];
    if (idx >= 0) {
      next[idx] = list;
    } else {
      next.add(list);
    }
    state = next;
    await ref.read(storageServiceProvider).saveLists(state);
  }

  Future<void> delete(String id) async {
    state = state.where((l) => l.id != id).toList();
    await ref.read(storageServiceProvider).saveLists(state);
  }
}

// ─── Settings ──────────────────────────────────────────────────────────

final selectedLevelProvider = NotifierProvider<SelectedLevelNotifier, int>(
  SelectedLevelNotifier.new,
);

class SelectedLevelNotifier extends Notifier<int> {
  @override
  int build() {
    final storage = ref.read(storageServiceProvider);
    final level = storage.getSelectedLevel().clamp(1, 8);
    // Persist the initial choice before the first round changes totalTests.
    storage.setSelectedLevel(level).ignore();
    return level;
  }

  Future<void> set(int v) async {
    state = v.clamp(1, 8);
    await ref.read(storageServiceProvider).setSelectedLevel(state);
  }
}

// ─── Daily AI credits (free tier) ──────────────────────────────────────

final aiCreditsProvider = NotifierProvider<AiCreditsNotifier, int>(
  AiCreditsNotifier.new,
);

class AiCreditsNotifier extends Notifier<int> {
  @override
  int build() {
    // Re-read storage when the date rolls over so the daily credit renews
    // without a process restart.
    ref.watch(dayTickProvider);
    return ref.read(storageServiceProvider).getAiCredits();
  }

  Future<void> consume() async {
    if (state <= 0) return;
    state = state - 1;
    await ref.read(storageServiceProvider).setAiCredits(state);
  }

  Future<void> grant(int amount) async {
    state = state + amount;
    await ref.read(storageServiceProvider).setAiCredits(state);
  }
}
