import 'dart:collection';

import '../models/arm_model_state.dart';
import '../models/interaction_event.dart';
import 'storage_adapter.dart';

/// Fast, zero-dependency in-memory [StorageAdapter] implementation.
///
/// Ideal for unit tests, 1,000-session convergence simulations (T-08),
/// and ephemeral sessions where disk persistence is not required.
class InMemoryStorageAdapter implements StorageAdapter {
  /// Creates an [InMemoryStorageAdapter].
  ///
  /// [maxEventsPerSlot] caps stored telemetry per slot (oldest events are
  /// evicted first) to keep memory usage bounded.
  InMemoryStorageAdapter({this.maxEventsPerSlot = 500})
      : assert(maxEventsPerSlot > 0, 'maxEventsPerSlot must be positive');

  /// Maximum number of [InteractionEvent]s retained per `slotId`.
  final int maxEventsPerSlot;

  final Map<String, ListQueue<InteractionEvent>> _eventsBySlot =
      <String, ListQueue<InteractionEvent>>{};
  final Map<String, Map<String, ArmModelState>> _armsBySlot =
      <String, Map<String, ArmModelState>>{};
  final Map<String, int> _sessionCounts = <String, int>{};

  bool _initialized = false;
  bool _closed = false;

  /// Whether [initialize] has been called and [close] has not.
  bool get isOpen => _initialized && !_closed;

  void _ensureOpen() {
    if (_closed) {
      throw StateError('InMemoryStorageAdapter has been closed.');
    }
    if (!_initialized) {
      _initialized = true;
    }
  }

  @override
  Future<void> initialize() async {
    _closed = false;
    _initialized = true;
  }

  @override
  Future<void> close() async {
    _closed = true;
    _initialized = false;
  }

  @override
  Future<void> saveEvent(InteractionEvent event) async {
    _ensureOpen();
    final queue = _eventsBySlot.putIfAbsent(
      event.slotId,
      ListQueue<InteractionEvent>.new,
    );
    queue.addFirst(event);
    while (queue.length > maxEventsPerSlot) {
      queue.removeLast();
    }
  }

  @override
  Future<List<InteractionEvent>> getEvents(String slotId, {int? limit}) async {
    _ensureOpen();
    assert(limit == null || limit >= 0, 'limit must be non-negative');
    final queue = _eventsBySlot[slotId];
    if (queue == null || queue.isEmpty || limit == 0) {
      return const <InteractionEvent>[];
    }
    if (limit == null || limit >= queue.length) {
      return List<InteractionEvent>.unmodifiable(queue);
    }
    return List<InteractionEvent>.unmodifiable(queue.take(limit));
  }

  @override
  Future<void> saveArmState(ArmModelState state) async {
    _ensureOpen();
    final slotArms = _armsBySlot.putIfAbsent(
      state.slotId,
      () => <String, ArmModelState>{},
    );
    slotArms[state.itemId] = state;
  }

  @override
  Future<ArmModelState?> getArmState(String slotId, String itemId) async {
    _ensureOpen();
    return _armsBySlot[slotId]?[itemId];
  }

  @override
  Future<Map<String, ArmModelState>> getSlotArmStates(String slotId) async {
    _ensureOpen();
    final slotArms = _armsBySlot[slotId];
    if (slotArms == null || slotArms.isEmpty) {
      return const <String, ArmModelState>{};
    }
    return Map<String, ArmModelState>.unmodifiable(slotArms);
  }

  @override
  Future<int> getSessionCount(String slotId) async {
    _ensureOpen();
    return _sessionCounts[slotId] ?? 0;
  }

  @override
  Future<int> incrementSessionCount(String slotId) async {
    _ensureOpen();
    final next = (_sessionCounts[slotId] ?? 0) + 1;
    _sessionCounts[slotId] = next;
    return next;
  }

  @override
  Future<void> clearSlot(String slotId) async {
    _ensureOpen();
    _eventsBySlot.remove(slotId);
    _armsBySlot.remove(slotId);
    _sessionCounts.remove(slotId);
  }

  @override
  Future<void> clearAll() async {
    _ensureOpen();
    _eventsBySlot.clear();
    _armsBySlot.clear();
    _sessionCounts.clear();
  }
}
