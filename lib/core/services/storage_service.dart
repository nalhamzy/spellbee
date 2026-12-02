import 'dart:convert';
import 'package:spellbee/core/models/adventure.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spellbee/core/models/learning_history.dart';
import 'package:spellbee/core/models/player_stats.dart';
import 'package:spellbee/core/models/premium_state.dart';
import 'package:spellbee/core/models/progression.dart';
import 'package:spellbee/core/models/word_list.dart';
import 'package:spellbee/core/services/pending_verification.dart';
import 'package:spellbee/core/services/tts_service.dart';
import 'package:spellbee/core/utils/day_key.dart';

/// SharedPreferences-backed, on-device only. No cloud, no account.
class StorageService implements PendingVerificationStore {
  final SharedPreferences _prefs;
  StorageService(this._prefs);

  /// For small self-contained stores (review prompt, reminders) that keep
  /// their own keys.
  SharedPreferences get preferences => _prefs;

  static const _kAdventures = 'sb.adventures.v1';
  AdventureProgress loadAdventures() =>
      AdventureProgress(_prefs.getStringList(_kAdventures) ?? const []);

  Future<void> saveAdventures(AdventureProgress progress) async {
    if (!await _prefs.setStringList(
      _kAdventures,
      progress.completed.toList(),
    )) {
      throw StateError('Could not save adventure progress');
    }
  }

  // ── Custom word lists ──────────────────────────────────────────────

  static const _kLists = 'sb.lists.v1';

  List<WordList> loadLists() {
    final raw = _prefs.getStringList(_kLists) ?? const [];
    return raw
        .map((e) {
          try {
            return WordList.decode(e);
          } catch (_) {
            return null;
          }
        })
        .whereType<WordList>()
        .toList();
  }

  Future<void> saveLists(List<WordList> lists) async {
    await _prefs.setStringList(_kLists, lists.map((l) => l.encode()).toList());
  }

  // Independent recall starts with this release, without backfilling old scores.
  static const _kLearning = 'sb.learning.v1';

  Map<String, WordReview> loadLearning() {
    final raw = _prefs.getString(_kLearning);
    if (raw == null) return {};
    try {
      final entries = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, WordReview>{};
      for (final entry in entries.entries) {
        try {
          result[entry.key] = WordReview.fromJson(
            entry.value as Map<String, dynamic>,
          );
        } catch (_) {
          /* Preserve other readable records. */
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveLearning(Map<String, WordReview> history) async {
    if (!await _prefs.setString(
      _kLearning,
      jsonEncode(history.map((key, value) => MapEntry(key, value.toJson()))),
    )) {
      throw StateError('Could not save learning progress');
    }
  }

  // ── Mock bee: longest run per grade ────────────────────────────────

  static const _kMockBee = 'sb.mockbee.v1';

  Map<int, int> loadMockBeeBest() {
    final raw = _prefs.getString(_kMockBee);
    if (raw == null) return const {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries)
          int.parse(e.key): (e.value as num).toInt(),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> saveMockBeeBest(Map<int, int> best) => _prefs.setString(
    _kMockBee,
    jsonEncode({for (final e in best.entries) '${e.key}': e.value}),
  );

  // ── Player stats ───────────────────────────────────────────────────

  static const _kStats = 'sb.stats.v1';

  PlayerStats loadStats() {
    final raw = _prefs.getString(_kStats);
    if (raw == null) return const PlayerStats();
    try {
      return PlayerStats.decode(raw);
    } catch (_) {
      return const PlayerStats();
    }
  }

  Future<void> saveStats(PlayerStats s) =>
      _prefs.setString(_kStats, s.encode());

  // ── Progression (honey, rank, quests, badges) ──────────────────────

  static const _kProgression = 'sb.progress.v1';

  Progression loadProgression() {
    final raw = _prefs.getString(_kProgression);
    if (raw == null) return const Progression();
    try {
      return Progression.decode(raw);
    } catch (_) {
      return const Progression();
    }
  }

  Future<void> saveProgression(Progression p) =>
      _prefs.setString(_kProgression, p.encode());

  // ── Premium ─────────────────────────────────────────────────────────

  static const _kPremium = 'sb.premium.v1';

  PremiumState loadPremium() {
    final raw = _prefs.getString(_kPremium);
    if (raw == null) return const PremiumState();
    try {
      return PremiumState.decode(raw);
    } catch (_) {
      return const PremiumState();
    }
  }

  Future<void> savePremium(PremiumState s) async {
    if (!await _prefs.setString(_kPremium, s.encode())) {
      throw StateError('Could not save premium access');
    }
  }

  // ── Purchases awaiting server verification ─────────────────────────

  static const _kPendingVerifications = 'sb.premium.pendingVerify.v1';

  @override
  List<PendingVerification> loadPendingVerifications() =>
      PendingVerification.decodeAll(_prefs.getString(_kPendingVerifications));

  @override
  Future<void> savePendingVerifications(List<PendingVerification> items) async {
    if (items.isEmpty) {
      await _prefs.remove(_kPendingVerifications);
      return;
    }
    await _prefs.setString(
      _kPendingVerifications,
      PendingVerification.encodeAll(items),
    );
  }

  // ── Settings ────────────────────────────────────────────────────────

  static const _kSelectedLevel = 'sb.settings.level';
  static const _kParentPin = 'sb.settings.pin';
  static const _kVoiceSpeed = 'sb.settings.voiceSpeed';
  static const _kVoiceQuality = 'sb.settings.voiceQuality';
  static const _kOpenAiVoice = 'sb.settings.openAiVoice';
  static const _kAutoListen = 'sb.settings.autoListen';

  int getSelectedLevel() =>
      _prefs.getInt(_kSelectedLevel) ?? (loadStats().totalTests > 0 ? 3 : 1);
  Future<void> setSelectedLevel(int v) => _prefs.setInt(_kSelectedLevel, v);

  /// Returns 0 (calm), 1 (normal) or 2 (fast). Defaults to calm for early
  /// readers who need extra spacing between sounds.
  int getVoiceSpeedIndex() => _prefs.getInt(_kVoiceSpeed) ?? 0;
  Future<void> setVoiceSpeedIndex(int v) => _prefs.setInt(_kVoiceSpeed, v);

  int getVoiceQualityIndex({bool premium = false}) =>
      _prefs.getInt(_kVoiceQuality) ??
      (premium ? VoiceQuality.studio.index : VoiceQuality.device.index);
  Future<void> setVoiceQualityIndex(int v) => _prefs.setInt(_kVoiceQuality, v);

  String getOpenAiVoice() =>
      _prefs.getString(_kOpenAiVoice) ?? kOpenAiStudioVoices.first.id;
  Future<void> setOpenAiVoice(String voice) =>
      _prefs.setString(_kOpenAiVoice, voice);

  /// Hands-free spell-aloud: the mic opens by itself after the pronouncer
  /// finishes the word. On by default — the mode is opt-in already.
  bool getAutoListen() => _prefs.getBool(_kAutoListen) ?? true;
  Future<void> setAutoListen(bool v) => _prefs.setBool(_kAutoListen, v);

  String? getParentPin() => _prefs.getString(_kParentPin);
  Future<void> setParentPin(String? pin) async {
    if (pin == null || pin.isEmpty) {
      await _prefs.remove(_kParentPin);
    } else {
      await _prefs.setString(_kParentPin, pin);
    }
  }

  // ── One local day boundary (1.4.0 migration) ───────────────────────

  static const _kDayKeyVersion = 'sb.daykey.version';

  /// Before 1.4.0 the daily word streak and the quest day were stored as UTC
  /// day numbers. Converts them once to local day keys, keeping their
  /// distance from today, so an existing streak survives the upgrade.
  /// Returns true when it migrated something.
  Future<bool> migrateToLocalDayKeys({
    DateTime? now,
    int Function(DateTime instant)? localDayOf,
  }) async {
    if ((_prefs.getInt(_kDayKeyVersion) ?? 1) >= 2) return false;
    final at = now ?? DateTime.now();
    int convert(int legacy) =>
        migrateLegacyDay(legacy, now: at, localDayOf: localDayOf);
    var migrated = false;
    final stats = loadStats();
    final lastDaily = stats.lastDailyEpochDay;
    if (lastDaily != null) {
      await saveStats(stats.copyWith(lastDailyEpochDay: convert(lastDaily)));
      migrated = true;
    }
    final progress = loadProgression();
    if (progress.questDay != 0) {
      await saveProgression(
        progress.copyWith(questDay: convert(progress.questDay)),
      );
      migrated = true;
    }
    await _prefs.setInt(_kDayKeyVersion, 2);
    return migrated;
  }

  // ── Daily AI credit tracking (free-tier AI limits) ────────────────

  static const _kAiCreditsPrefix = 'sb.ai.credits.';

  /// Local calendar date, the same boundary as [localDayKey]. The string
  /// format is unchanged so today's credits and counters survive upgrades.
  String _todayKey() {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  int getAiCredits() => _prefs.getInt('$_kAiCreditsPrefix${_todayKey()}') ?? 1;
  Future<void> setAiCredits(int v) =>
      _prefs.setInt('$_kAiCreditsPrefix${_todayKey()}', v);

  // ── Generic per-day counters (free-tier caps on mini-games) ───────

  static const _kDailyPrefix = 'sb.daily.';

  int getDailyCount(String name) =>
      _prefs.getInt('$_kDailyPrefix$name.${_todayKey()}') ?? 0;
  Future<void> setDailyCount(String name, int v) =>
      _prefs.setInt('$_kDailyPrefix$name.${_todayKey()}', v);

  // ── Utility ─────────────────────────────────────────────────────────

  /// Only used by tests / debug.
  String exportAll() => jsonEncode({
    'lists': _prefs.getStringList(_kLists),
    'stats': _prefs.getString(_kStats),
    'premium': jsonEncode(loadPremium().toJson(includeCredential: false)),
    'progress': _prefs.getString(_kProgression),
  });
}
