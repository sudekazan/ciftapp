import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

/// Reads a time from a Firestore document, whichever way it was written.
DateTime? parseCloudTime(Object? value) => switch (value) {
      Timestamp t => t.toDate(),
      DateTime d => d,
      int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      String s => DateTime.tryParse(s),
      _ => null,
    };
