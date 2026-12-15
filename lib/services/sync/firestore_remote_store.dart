import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'remote_store.dart';

/// RemoteStore nad Cloud Firestore: `users/{uid}/{collection}/{id}`.
class FirestoreRemoteStore implements RemoteStore {
  final FirebaseFirestore _firestore;

  /// Brez odgovora strežnika v tem času štejemo, da povezave ni.
  final Duration timeout;

  FirestoreRemoteStore(
    this._firestore, {
    this.timeout = const Duration(seconds: 20),
  });

  /// Firestore z izklopljenim lastnim predpomnilnikom: podatke na napravi
  /// že hrani SQLite, brez povezave pa želimo hitro napako namesto
  /// zahteve, ki čaka v nedogled.
  factory FirestoreRemoteStore.instance() {
    final firestore = FirebaseFirestore.instance;
    firestore.settings = const Settings(persistenceEnabled: false);
    return FirestoreRemoteStore(firestore);
  }

  CollectionReference<Map<String, dynamic>> _collection(
    String uid,
    String collection,
  ) => _firestore.collection('users').doc(uid).collection(collection);

  @override
  Future<void> push(
    String uid,
    String collection,
    List<Map<String, Object?>> rows,
  ) => _guard(() async {
    final ref = _collection(uid, collection);
    // Firestore dovoli največ 500 zapisov v enem paketu.
    for (var i = 0; i < rows.length; i += 400) {
      final batch = _firestore.batch();
      for (final row in rows.skip(i).take(400)) {
        batch.set(ref.doc(row['id']! as String), {
          ...row,
          serverUpdatedField: FieldValue.serverTimestamp(),
        });
      }
      await batch.commit().timeout(timeout);
    }
  });

  @override
  Future<List<Map<String, Object?>>> pull(
    String uid,
    String collection,
    int since,
  ) => _guard(() async {
    final snapshot = await _collection(uid, collection)
        .where(
          serverUpdatedField,
          isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(since),
        )
        .orderBy(serverUpdatedField)
        .get(const GetOptions(source: Source.server))
        .timeout(timeout);
    return [
      for (final doc in snapshot.docs)
        {
          ...doc.data(),
          serverUpdatedField: (doc.data()[serverUpdatedField] as Timestamp)
              .millisecondsSinceEpoch,
        },
    ];
  });

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on TimeoutException {
      throw const SyncException(
        'Strežnik se ne odziva. Spremembe bodo poslane, ko bo povezava '
        'spet na voljo.',
        offline: true,
      );
    } on FirebaseException catch (e) {
      throw switch (e.code) {
        'unavailable' || 'deadline-exceeded' => const SyncException(
          'Ni povezave s strežnikom. Spremembe bodo poslane, ko bo '
          'povezava spet na voljo.',
          offline: true,
        ),
        'permission-denied' || 'unauthenticated' => const SyncException(
          'Strežnik je zavrnil dostop do podatkov. Odjavi se in se '
          'ponovno prijavi.',
        ),
        _ => SyncException('Sinhronizacija ni uspela (${e.code}).'),
      };
    }
  }
}
