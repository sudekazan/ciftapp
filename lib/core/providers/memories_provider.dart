import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:firebase_core/firebase_core.dart';
import '../models/memory_item.dart';
import '../models/model_json.dart';
import '../services/couple_data_store.dart';
import '../services/photo_storage.dart';
import '../services/synced_list.dart';
import 'couple_bound_provider.dart';

class MemoriesProvider extends ChangeNotifier with CoupleBoundProvider {
  MemoriesProvider({CoupleDataStore? store})
      : dataStore = store ?? FirestoreCoupleDataStore.instance {
    _memories = SyncedList(
      collection: 'memories',
      fromJson: MemoryItemJson.fromJson,
      toJson: (m) => m.toJson(),
      idOf: (m) => m.id,
      onChanged: _rebuildResolved,
      newestFirst: true,
    );
    _countdowns = SyncedList(
      collection: 'countdowns',
      fromJson: CountdownEventJson.fromJson,
      toJson: (c) => c.toJson(),
      idOf: (c) => c.id,
      onChanged: notifyListeners,
    );
    ready = _load();
  }

  @override
  final CoupleDataStore dataStore;
  @override
  late final Future<void> ready;

  late final SyncedList<MemoryItem> _memories;
  late final SyncedList<CountdownEvent> _countdowns;
  List<MemoryItem> _resolvedMemories = const [];
  bool _isLoaded = false;

  @override
  Iterable<SyncedList> get syncedLists => [_memories, _countdowns];

  List<MemoryItem> get memories => _resolvedMemories;
  List<CountdownEvent> get countdowns => _countdowns.items;
  bool get isLoaded => _isLoaded;

  /// Memories of earlier years on today's month and day ("1 year ago today"),
  /// most recent year first. 29 February shows on 28 February in other years.
  List<MemoryItem> onThisDay([DateTime? now]) {
    final today = now ?? DateTime.now();
    final leap = DateTime(today.year, 3, 0).day == 29;
    bool matches(DateTime d) =>
        (d.month == today.month && d.day == today.day) ||
        (!leap && today.month == 2 && today.day == 28 && d.month == 2 && d.day == 29);
    return memories.where((m) => m.date.year < today.year && matches(m.date)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  /// Couple space new photos should be uploaded to.
  String? get coupleId => _memories.coupleId;

  Future<void> _load() async {
    await PhotoStorage.initLocalDir();
    for (final list in syncedLists) {
      await list.loadLocal();
    }
    _isLoaded = true;
    _rebuildResolved();
  }

  /// Local photo paths are re-mapped to the current app container
  /// (it can change between iOS app updates).
  void _rebuildResolved() {
    _resolvedMemories = List.unmodifiable(_memories.items.map(
      (m) => m.copyWith(imageUrls: m.imageUrls.map(PhotoStorage.resolveSync).toList()),
    ));
    notifyListeners();
  }

  @override
  void onCoupleBound(String? coupleId) {
    if (coupleId != null) unawaited(retryPendingUploads());
  }

  bool _syncing = false;

  /// Asked again while a sync was running (e.g. a memory saved during an
  /// upload): one more pass runs when the current one ends.
  bool _syncAgain = false;

  /// Whether some photos of [memory] exist only on the author's device.
  bool hasPendingUpload(MemoryItem memory) => memory.imageUrls.any((u) => !u.startsWith('http'));

  /// Uploads photos that only exist on this device so the partner can see
  /// them, and copies this user's photos that still live in another couple
  /// space (the own space from before pairing) into the current one, so they
  /// survive when that space is deleted. Safe to call often (app resume).
  Future<void> retryPendingUploads() async {
    final coupleId = _memories.coupleId;
    if (coupleId == null || Firebase.apps.isEmpty) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        await _syncPhotos(coupleId);
      } while (_syncAgain && _memories.coupleId == coupleId);
    } catch (e) {
      debugPrint('MemoriesProvider: Cloud photo sync error: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncPhotos(String coupleId) async {
    final myUid = dataStore.currentUid;
    for (final memory in _memories.items) {
      final mine = _memories.authorOf(memory.id) == null || _memories.authorOf(memory.id) == myUid;
      if (!mine) continue;
      // A memory's photos go up at the same time.
      final replacements = await Future.wait(memory.imageUrls.map((url) async {
        if (!url.startsWith('http')) {
          final file = File(PhotoStorage.resolveSync(url));
          return await file.exists() ? PhotoStorage.uploadToCloud(file, coupleId) : null;
        }
        return PhotoStorage.isInCouple(url, coupleId) ? null : PhotoStorage.copyToCouple(url, coupleId);
      }));
      final uploaded = <String, String>{
        for (var i = 0; i < replacements.length; i++)
          if (replacements[i] != null) memory.imageUrls[i]: replacements[i]!,
      };
      if (uploaded.isEmpty || _memories.coupleId != coupleId) continue;
      // Applied to the latest version: the memory may have been edited
      // while its photos were uploading.
      final latest = _memories.byId(memory.id);
      if (latest != null) {
        _memories.put(latest.copyWith(imageUrls: latest.imageUrls.map((u) => uploaded[u] ?? u).toList()));
      }
      for (final path in uploaded.keys.where((u) => !u.startsWith('http'))) {
        await PhotoStorage.deleteUploadedLocal(path);
      }
    }
  }

  /// Clears this device's data (account deletion). Cloud photos are removed
  /// with the couple space; the partner keeps shared memories.
  Future<void> clearAll() async {
    await PhotoStorage.deleteLocal(_memories.items.expand((m) => m.imageUrls.map(PhotoStorage.resolveSync)));
    for (final list in syncedLists) {
      await list.clearLocal();
    }
    _rebuildResolved();
  }

  void addMemory({
    required String title,
    required String note,
    required DateTime date,
    String? location,
    String? mood,
    List<String> imageUrls = const [],
    List<String> tags = const [],
  }) {
    _memories.put(MemoryItem(
      id: const Uuid().v4(),
      title: title,
      note: note,
      date: date,
      location: location,
      mood: mood,
      imageUrls: imageUrls,
      tags: tags,
    ));
  }

  /// Replaces an edited memory; photos removed from it are deleted.
  void updateMemory(MemoryItem memory) {
    final previous = _memories.byId(memory.id);
    if (previous != null) {
      final removed = previous.imageUrls.where((u) => !memory.imageUrls.contains(u));
      if (removed.isNotEmpty) PhotoStorage.delete(removed);
    }
    _memories.put(memory);
  }

  void deleteMemory(String id) {
    final memory = _memories.byId(id);
    if (memory != null) PhotoStorage.delete(memory.imageUrls);
    _memories.remove(id);
  }

  void toggleFavorite(String id) {
    final item = _memories.byId(id);
    if (item != null) _memories.put(item.copyWith(isFavorite: !item.isFavorite));
  }

  void addCountdown({
    required String titleTr,
    required String titleEn,
    required DateTime targetDate,
    String icon = 'heart',
    CountdownRepeat repeat = CountdownRepeat.none,
  }) {
    // Repeating days are stored once (CountdownEvent.nextOccurrence).
    _countdowns.put(CountdownEvent(
      id: const Uuid().v4(),
      titleTr: titleTr,
      titleEn: titleEn,
      targetDate: targetDate,
      icon: icon,
      repeat: repeat,
    ));
  }

  void updateCountdown(CountdownEvent item) => _countdowns.put(item);

  /// Removes a special day and returns it so the removal can be undone.
  CountdownEvent? deleteCountdown(String id) => _countdowns.remove(id);

  void restoreCountdown(CountdownEvent item) => _countdowns.put(item);

  @override
  void dispose() {
    disposeSyncedLists();
    super.dispose();
  }
}
