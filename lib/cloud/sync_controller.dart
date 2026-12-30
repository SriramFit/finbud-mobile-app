import 'cloud_sync.dart';

/// Domain-facing sync controller.
///
/// Wraps [CloudSync] transport/persistence concerns and defines the conflict
/// policy for household sync:
/// - last-write-wins using server `updated_at` timestamps
/// - soft deletes via `deleted_at` tombstones (see supabase/soft_delete_conflict_resolution.sql)
///
/// Current client merge is still id-based; server timestamps/tombstones are the
/// migration path for deterministic multi-device conflict resolution.
class SyncController {
  SyncController(this._sync);

  final CloudSync _sync;

  CloudSync get sync => _sync;
}
