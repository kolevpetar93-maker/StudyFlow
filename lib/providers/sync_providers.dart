import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/database/app_database.dart';
import '../services/sync/firestore_remote_store.dart';
import '../services/sync/remote_store.dart';
import '../services/sync/sync_service.dart';
import 'data_providers.dart';

/// Firestore, oziroma null, če se Firebase ob zagonu ni povezal.
final remoteStoreProvider = Provider<RemoteStore?>(
  (ref) =>
      ref.watch(firebaseReadyProvider) ? FirestoreRemoteStore.instance() : null,
);

final syncServiceProvider = Provider<SyncService?>((ref) {
  final remote = ref.watch(remoteStoreProvider);
  if (remote == null) return null;
  return SyncService(
    ref.watch(databaseProvider),
    remote,
    now: ref.watch(clockProvider),
  );
});

/// Ali ima naprava omrežno povezavo (Wi-Fi, mobilni podatki ...).
final onlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  bool online(List<ConnectivityResult> r) =>
      r.any((c) => c != ConnectivityResult.none);
  yield online(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(online);
});

/// Ali naj se sinhronizacija sproža sama (v widget testih izklopljeno).
final autoSyncProvider = Provider<bool>((ref) => true);

enum SyncPhase { guest, idle, syncing, offline, error }

class SyncStatus {
  final SyncPhase phase;
  final int pending;
  final DateTime? lastSyncedAt;
  final String? message;
  const SyncStatus(
    this.phase, {
    this.pending = 0,
    this.lastSyncedAt,
    this.message,
  });

  static const guest = SyncStatus(SyncPhase.guest);
}

/// Sproži sinhronizacijo in hrani njeno stanje za prikaz (#21):
/// ob prijavi, ob obnovitvi povezave, ob vrnitvi v aplikacijo, vsako
/// minuto, dokler je aplikacija odprta, in na zahtevo uporabnika.
class SyncController extends Notifier<SyncStatus> {
  static const interval = Duration(minutes: 1);

  bool _running = false;

  @override
  SyncStatus build() {
    final uid = ref.watch(currentUserIdProvider);
    if (uid == guestUserId) return SyncStatus.guest;

    if (ref.watch(autoSyncProvider)) {
      final timer = Timer.periodic(interval, (_) => syncNow());
      final lifecycle = AppLifecycleListener(onResume: syncNow);
      ref.onDispose(() {
        timer.cancel();
        lifecycle.dispose();
      });
      ref.listen<AsyncValue<bool>>(onlineProvider, (previous, next) {
        // Povezava je spet na voljo: pošljemo, kar je čakalo.
        if (previous?.value == false && next.value == true) syncNow();
      });
      Future.microtask(syncNow);
    }
    return const SyncStatus(SyncPhase.idle);
  }

  Future<void> syncNow() async {
    final uid = ref.read(currentUserIdProvider);
    if (uid == guestUserId || _running) return;
    final service = ref.read(syncServiceProvider);
    if (service == null) {
      state = const SyncStatus(
        SyncPhase.error,
        message: 'Povezava s Firebase ob zagonu ni uspela.',
      );
      return;
    }

    _running = true;
    try {
      final pending = await service.pendingChanges(uid);
      final last = await service.lastSyncedAt(uid);
      if (ref.read(onlineProvider).value == false) {
        state = SyncStatus(
          SyncPhase.offline,
          pending: pending,
          lastSyncedAt: last,
          message:
              'Ni povezave. Spremembe bodo poslane, ko bo povezava '
              'spet na voljo.',
        );
        return;
      }
      state = SyncStatus(
        SyncPhase.syncing,
        pending: pending,
        lastSyncedAt: last,
      );
      final result = await service.sync(uid);
      if (ref.read(currentUserIdProvider) != uid) return;
      if (result.pulled > 0) _refreshData();
      state = SyncStatus(
        SyncPhase.idle,
        pending: await service.pendingChanges(uid),
        lastSyncedAt: await service.lastSyncedAt(uid),
      );
    } on SyncException catch (e) {
      state = SyncStatus(
        e.offline ? SyncPhase.offline : SyncPhase.error,
        pending: state.pending,
        lastSyncedAt: state.lastSyncedAt,
        message: e.message,
      );
    } catch (e) {
      state = SyncStatus(
        SyncPhase.error,
        pending: state.pending,
        lastSyncedAt: state.lastSyncedAt,
        message: 'Sinhronizacija ni uspela.',
      );
    } finally {
      _running = false;
    }
  }

  /// Zasloni pokažejo podatke, ki so prišli z drugih naprav.
  void _refreshData() {
    ref.invalidate(subjectsProvider);
    ref.invalidate(archivedSubjectsProvider);
    ref.invalidate(subjectTaskCountsProvider);
    ref.invalidate(openTasksProvider);
    ref.invalidate(studyStatsProvider);
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);
