import 'package:studyflow/services/sync/remote_store.dart';

/// Firestore v pomnilniku. Strežniški čas je števec, ki narašča z vsakim
/// zapisom, kot `FieldValue.serverTimestamp()`.
class FakeRemoteStore implements RemoteStore {
  /// uid -> zbirka -> id -> dokument
  final Map<String, Map<String, Map<String, Map<String, Object?>>>> data = {};
  int _clock = 1000;

  /// Če je true, vsak klic vrne napako brez povezave.
  bool offline = false;

  void _check() {
    if (offline) {
      throw const SyncException('Ni povezave s strežnikom.', offline: true);
    }
  }

  Map<String, Map<String, Object?>> docs(String uid, String collection) =>
      data.putIfAbsent(uid, () => {}).putIfAbsent(collection, () => {});

  @override
  Future<void> push(
    String uid,
    String collection,
    List<Map<String, Object?>> rows,
  ) async {
    _check();
    final target = docs(uid, collection);
    for (final row in rows) {
      target[row['id']! as String] = {...row, serverUpdatedField: ++_clock};
    }
  }

  @override
  Future<List<Map<String, Object?>>> pull(
    String uid,
    String collection,
    int since,
  ) async {
    _check();
    final rows =
        [
          for (final doc in docs(uid, collection).values)
            if ((doc[serverUpdatedField]! as int) > since) Map.of(doc),
        ]..sort(
          (a, b) => (a[serverUpdatedField]! as int).compareTo(
            b[serverUpdatedField]! as int,
          ),
        );
    return rows;
  }
}
