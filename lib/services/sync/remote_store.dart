/// Oddaljena shramba za sinhronizacijo (#21). Vmesnik loči logiko
/// sinhronizacije od Firestore, zato jo lahko testiramo z bazo v
/// pomnilniku (FakeRemoteStore v testih).
abstract class RemoteStore {
  /// Zapiše vrstice v zbirko `users/{uid}/{collection}`. Vsaka vrstica
  /// dobi strežniški čas spremembe (`server_updated`).
  Future<void> push(
    String uid,
    String collection,
    List<Map<String, Object?>> rows,
  );

  /// Vrne vrstice, ki jih je strežnik spremenil po času [since]
  /// (milisekunde). Vsaka vrstica ima `server_updated` v milisekundah.
  Future<List<Map<String, Object?>>> pull(
    String uid,
    String collection,
    int since,
  );
}

/// Napaka pri sinhronizaciji z razumljivim slovenskim sporočilom.
class SyncException implements Exception {
  final String message;

  /// Ali je vzrok manjkajoča povezava (aplikacija poskusi znova sama).
  final bool offline;
  const SyncException(this.message, {this.offline = false});

  @override
  String toString() => 'SyncException: $message';
}

/// Ime polja s strežniškim časom spremembe v Firestore.
const serverUpdatedField = 'server_updated';
