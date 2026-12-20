import '../models/arm_model_state.dart';
import '../models/interaction_event.dart';

/// Optional transformation hook for encrypting persisted payloads at rest.
typedef StoragePayloadTransform = String Function(String payload);

/// Abstract persistence contract for storing on-device telemetry events,
/// Contextual Bandit model matrices/weights, and session guardrail counters
/// strictly on the user's device.
abstract class StorageAdapter {
  /// Initializes the underlying local storage engine.
  ///
  /// Implementations should be idempotent if called more than once.
  Future<void> initialize();

  /// Closes the underlying storage resources cleanly.
  Future<void> close();

  /// Persists a single [InteractionEvent] locally.
  Future<void> saveEvent(InteractionEvent event);

  /// Retrieves stored [InteractionEvent]s for [slotId], ordered newest-first.
  ///
  /// When [limit] is provided, at most [limit] most recent events are returned.
  Future<List<InteractionEvent>> getEvents(String slotId, {int? limit});

  /// Inserts or updates an [ArmModelState] keyed by `(state.slotId, state.itemId)`.
  Future<void> saveArmState(ArmModelState state);

  /// Retrieves the persisted [ArmModelState] for `(slotId, itemId)`, or `null`
  /// if this arm has never been trained yet.
  Future<ArmModelState?> getArmState(String slotId, String itemId);

  /// Batch-loads all persisted [ArmModelState]s for [slotId] keyed by `itemId`.
  ///
  /// Used at screen/session entry to keep ranking inference under 10ms.
  Future<Map<String, ArmModelState>> getSlotArmStates(String slotId);

  /// Returns the number of completed sessions recorded for [slotId].
  ///
  /// Used by the `minSessionsBeforeReorder` muscle-memory guardrail.
  Future<int> getSessionCount(String slotId);

  /// Atomically increments and returns the session count for [slotId].
  Future<int> incrementSessionCount(String slotId);

  /// Deletes all locally stored events, arm states, and session counts for [slotId].
  Future<void> clearSlot(String slotId);

  /// Deletes all locally stored SDK data across all slots (e.g. on user logout).
  Future<void> clearAll();
}
