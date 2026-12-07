/// What the web build uses where the phones use files and system services: the browser's own
/// storage (through shared_preferences), no notifications, and a download for the export.
library;

import 'dart:convert';

import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/cheer_picker.dart';
import '../domain/day_key.dart';
import '../domain/json_file_mood_repository.dart';
import '../domain/mood_journal.dart';
import '../domain/mood_repository.dart';
import '../reminder/reminder_port.dart';
import '../settings/records_port.dart';
import 'journal_store.dart';

/// The journal as one text value in browser storage, in the same format as journal.json.
class PrefsMoodRepository implements MoodRepository {
  PrefsMoodRepository(this._prefs);

  final SharedPreferences _prefs;

  static const String key = 'journal.json';

  /// A value that could not be read is copied here once, so nothing is lost by a later write.
  static const String unreadableKey = 'journal.json.unreadable';

  @override
  Future<LoadResult> load() async {
    final text = _prefs.getString(key);
    if (text == null) return Loaded(MoodJournal.empty());
    try {
      return Loaded(JsonFileMoodRepository.decodeText(text));
    } on FormatException catch (e) {
      if (_prefs.getString(unreadableKey) == null) {
        await _prefs.setString(unreadableKey, text);
      }
      return LoadFailed(e.message);
    }
  }

  @override
  Future<bool> save(MoodJournal journal) async {
    final text = JsonFileMoodRepository.encodeText(journal);
    if (_prefs.getString(key) == text) return false;
    if (!await _prefs.setString(key, text)) {
      throw StateError('browser storage refused the journal');
    }
    return true;
  }

  @override
  Future<void> clear() async {
    await _prefs.remove(key);
    await _prefs.remove(unreadableKey);
  }
}

/// The cheer deck positions as one value in browser storage.
class PrefsCheerDeckStore implements CheerDeckStore {
  PrefsCheerDeckStore(this._prefs);

  final SharedPreferences _prefs;

  static const String key = 'cheer_decks.json';

  @override
  Future<CheerDeckSnapshot> load() async {
    final text = _prefs.getString(key);
    if (text == null) return const CheerDeckSnapshot.empty();
    try {
      return CheerDeckSnapshot.fromJson(jsonDecode(text));
    } on FormatException {
      return const CheerDeckSnapshot.empty();
    }
  }

  @override
  Future<bool> save(CheerDeckSnapshot snapshot) =>
      _prefs.setString(key, jsonEncode(snapshot.toJson()));
}

/// Browsers get no scheduled notifications here. Asking for permission says no, so the reminder
/// switch stays off.
class SilentNotificationPort implements NotificationPort {
  const SilentNotificationPort();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> scheduleDaily(int id, DateTime at, ReminderText text) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Stream<String> get taps => const Stream.empty();

  @override
  Future<String?> initialTap() async => null;
}

/// Records in the browser: the export hands the same journal.json over as a file.
class WebRecordsPort implements RecordsPort {
  WebRecordsPort(this.store);

  final JournalStore store;

  @override
  Future<bool> hasRecordToday() async =>
      store.journal.dayOf(DayKey.of(DateTime.now())).total > 0;

  @override
  Future<ExportOutcome> exportJournal() async {
    if (store.journal.days.isEmpty) return ExportOutcome.nothing;
    final bytes = utf8.encode(JsonFileMoodRepository.encodeText(store.journal));
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            name: 'journal.json',
            mimeType: 'application/json',
          ),
        ],
      ),
    );
    return shareFinished(result)
        ? ExportOutcome.shared
        : ExportOutcome.cancelled;
  }

  @override
  Future<void> deleteAll() => store.deleteAll();
}
