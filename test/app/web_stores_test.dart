import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mood_clicker/app/journal_store.dart';
import 'package:mood_clicker/app/web_stores.dart';
import 'package:mood_clicker/domain/cheer_picker.dart';
import 'package:mood_clicker/domain/json_file_mood_repository.dart';
import 'package:mood_clicker/domain/mood.dart';
import 'package:mood_clicker/domain/mood_journal.dart';
import 'package:mood_clicker/domain/mood_repository.dart';
import 'package:mood_clicker/settings/records_port.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final at = DateTime(2026, 12, 7, 12);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the browser journal round-trips in the journal.json format', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = PrefsMoodRepository(prefs);
    final journal = MoodJournal.empty()
        .withTap(Mood.happy, at)
        .withTap(Mood.happy, at)
        .withTap(Mood.sad, at);
    expect(await repo.save(journal), isTrue);
    expect(await repo.save(journal), isFalse, reason: 'same text is skipped');
    final loaded = await repo.load();
    expect(loaded, isA<Loaded>());
    final text = prefs.getString(PrefsMoodRepository.key)!;
    expect(text, JsonFileMoodRepository.encodeText(journal));
    expect(JsonFileMoodRepository.encodeText((loaded as Loaded).journal), text);
  });

  test('an unreadable browser journal is kept aside and reported', () async {
    SharedPreferences.setMockInitialValues({
      'flutter.${PrefsMoodRepository.key}': '{broken',
    });
    final prefs = await SharedPreferences.getInstance();
    final result = await PrefsMoodRepository(prefs).load();
    expect(result, isA<LoadFailed>());
    expect(prefs.getString(PrefsMoodRepository.unreadableKey), '{broken');
  });

  test('clearing removes the journal and the kept copy', () async {
    SharedPreferences.setMockInitialValues({
      'flutter.${PrefsMoodRepository.key}': '{}',
      'flutter.${PrefsMoodRepository.unreadableKey}': '{broken',
    });
    final prefs = await SharedPreferences.getInstance();
    await PrefsMoodRepository(prefs).clear();
    expect(prefs.getString(PrefsMoodRepository.key), isNull);
    expect(prefs.getString(PrefsMoodRepository.unreadableKey), isNull);
  });

  test('cheer deck positions survive in browser storage', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = PrefsCheerDeckStore(prefs);
    expect(await store.load(), isA<CheerDeckSnapshot>());
    const empty = CheerDeckSnapshot.empty();
    expect(await store.save(empty), isTrue);
    expect(
      jsonDecode(prefs.getString(PrefsCheerDeckStore.key)!),
      empty.toJson(),
    );
  });

  test('a damaged deck value reads as empty', () async {
    SharedPreferences.setMockInitialValues({
      'flutter.${PrefsCheerDeckStore.key}': 'not json',
    });
    final prefs = await SharedPreferences.getInstance();
    final snapshot = await PrefsCheerDeckStore(prefs).load();
    expect(snapshot.toJson(), const CheerDeckSnapshot.empty().toJson());
  });

  test('the browser has no reminders: permission is refused', () async {
    const port = SilentNotificationPort();
    await port.initialize();
    expect(await port.requestPermission(), isFalse);
    expect(await port.initialTap(), isNull);
  });

  test(
    'web records read today from the live journal and export nothing when empty',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = JournalStore(PrefsMoodRepository(prefs));
      store.load(MoodJournal.empty());
      final records = WebRecordsPort(store);
      expect(await records.hasRecordToday(), isFalse);
      expect(await records.exportJournal(), ExportOutcome.nothing);
      store.load(MoodJournal.empty().withTap(Mood.happy, DateTime.now()));
      expect(await records.hasRecordToday(), isTrue);
    },
  );
}
