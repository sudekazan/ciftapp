import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Whether the app currently works offline, without a connectivity package:
/// the couple document is watched with metadata changes, and a snapshot that
/// keeps coming from the local cache means the server is unreachable.
/// Writes made meanwhile stay queued by Firestore and sync later.
class ConnectionStatus {
  ConnectionStatus._();
  static final ConnectionStatus instance = ConnectionStatus._();

  /// Short cache-only moments (app start, a brief network switch) are not
  /// reported, so the banner does not flicker.
  static const offlineDelay = Duration(seconds: 3);

  final ValueNotifier<bool> offline = ValueNotifier(false);

  /// Local changes not yet written to the server.
  final ValueNotifier<bool> hasPendingWrites = ValueNotifier(false);

  StreamSubscription? _sub;
  Timer? _timer;
  String? _coupleId;

  /// Follows [coupleId]'s document; `null` stops watching.
  void watch(String? coupleId) {
    if (coupleId == _coupleId) return;
    _coupleId = coupleId;
    _sub?.cancel();
    _sub = null;
    if (coupleId == null || Firebase.apps.isEmpty) {
      report(fromCache: false, pendingWrites: false);
      return;
    }
    _sub = FirebaseFirestore.instance
        .collection('couples')
        .doc(coupleId)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (s) => report(fromCache: s.metadata.isFromCache, pendingWrites: s.metadata.hasPendingWrites),
          onError: (Object e) => debugPrint('ConnectionStatus: $e'),
        );
  }

  /// Applies one snapshot's metadata (public for tests).
  @visibleForTesting
  void report({required bool fromCache, required bool pendingWrites}) {
    hasPendingWrites.value = pendingWrites;
    _timer?.cancel();
    if (!fromCache) {
      offline.value = false;
      return;
    }
    _timer = Timer(offlineDelay, () => offline.value = true);
  }
}
