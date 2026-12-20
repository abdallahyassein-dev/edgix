import 'dart:collection';
import 'dart:convert';
import 'dart:js_interop';

import '../models/arm_model_state.dart';
import '../models/interaction_event.dart';
import 'storage_adapter.dart';

@JS('window.localStorage')
external _BrowserLocalStorage? get _browserLocalStorage;

extension type _BrowserLocalStorage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}

/// Persistent, zero-dependency browser [StorageAdapter] backed by
/// `window.localStorage` via `dart:js_interop`.
///
/// Works on both **Flutter Web (JS)** and **Flutter Web (WebAssembly / Wasm)**
/// with zero external dependencies, preserving learned Contextual Bandit state,
/// interaction history, and session counts across page reloads.
///
/// Features the same privacy and reliability hardening as
/// `LocalFileStorageAdapter`:
/// - **In-memory read cache** for sub-millisecond reads after [initialize].
/// - **Payload size guard** ([maxPayloadChars], default 2,000,000 chars) to
///   stay well within browser `localStorage` quotas (~5 MB).
/// - **Graceful fallback** in private browsing / quota-exceeded environments:
///   never crashes the UI if `window.localStorage` is blocked or full.
/// - **Optional Encryption-at-Rest** via [encrypt]/[decrypt] hooks.
class WebLocalStorageAdapter implements StorageAdapter {
  /// Creates a [WebLocalStorageAdapter] persisting under [storageKey] in
  /// `window.localStorage`.
  ///
  /// - [storageKey]: browser `localStorage` key (default `'edgix_state_v1'`).
  /// - [maxEventsPerSlot]: caps stored telemetry per slot (oldest evicted first).
  /// - [maxPayloadChars]: caps maximum readable payload length on [initialize].
  /// - [resetOnCorruption]: when `true` (default), corrupted or oversized data
  ///   resets cleanly to empty state instead of throwing.
  /// - [encrypt] and [decrypt]: optional pair of hooks for Encryption-at-Rest
  ///   (both must be provided together if used).
  WebLocalStorageAdapter({
    this.storageKey = defaultStorageKey,
    this.maxEventsPerSlot = 500,
    this.maxPayloadChars = defaultMaxPayloadChars,
    this.resetOnCorruption = true,
    this.encrypt,
    this.decrypt,
  }) : assert(maxEventsPerSlot > 0, 'maxEventsPerSlot must be positive') {
    if (storageKey.trim().isEmpty) {
      throw ArgumentError.value(storageKey, 'storageKey', 'must not be empty');
    }
    if (maxPayloadChars <= 0) {
      throw ArgumentError.value(
        maxPayloadChars,
        'maxPayloadChars',
        'must be strictly positive',
      );
    }
    if ((encrypt == null) != (decrypt == null)) {
      throw ArgumentError(
        'Both encrypt and decrypt must be provided together, or both omitted.',
      );
    }
  }

  /// Default `window.localStorage` key used by Edgix.
  static const String defaultStorageKey = 'edgix_state_v1';

  /// Default maximum readable payload length (2M characters, well within the
  /// typical 5 MB browser `localStorage` quota).
  static const int defaultMaxPayloadChars = 2 * 1024 * 1024;

  /// Current JSON schema version.
  static const int currentSchemaVersion = 1;

  /// Key used in `window.localStorage`.
  final String storageKey;

  /// Maximum number of [InteractionEvent]s retained per `slotId`.
  final int maxEventsPerSlot;

  /// Maximum readable payload length in characters enforced during [initialize].
  final int maxPayloadChars;

  /// Whether to recover cleanly with empty state if stored data is corrupted
  /// or oversized.
  final bool resetOnCorruption;

  /// Optional encryption transform applied before writing to `localStorage`.
  final StoragePayloadTransform? encrypt;

  /// Optional decryption transform applied after reading from `localStorage`.
  final StoragePayloadTransform? decrypt;

  final Map<String, ListQueue<InteractionEvent>> _eventsBySlot =
      <String, ListQueue<InteractionEvent>>{};
  final Map<String, Map<String, ArmModelState>> _armsBySlot =
      <String, Map<String, ArmModelState>>{};
  final Map<String, int> _sessionCounts = <String, int>{};

  bool _initialized = false;
  bool _closed = false;

  /// Whether [initialize] has completed and [close] has not been called.
  bool get isOpen => _initialized && !_closed;

  void _ensureOpen() {
    if (_closed) {
      throw StateError('WebLocalStorageAdapter has been closed.');
    }
    if (!_initialized) {
      throw StateError(
        'WebLocalStorageAdapter must be initialized before use. '
        'Call initialize() first.',
      );
    }
  }

  @override
  Future<void> initialize() async {
    if (_initialized && !_closed) {
      return;
    }
    _closed = false;
    _eventsBySlot.clear();
    _armsBySlot.clear();
    _sessionCounts.clear();

    String? rawStored;
    try {
      rawStored = _browserLocalStorage?.getItem(storageKey);
    } on Object {
      // Browser privacy mode or restricted iframe may block localStorage access.
      rawStored = null;
    }

    if (rawStored != null && rawStored.trim().isNotEmpty) {
      if (rawStored.length > maxPayloadChars) {
        if (!resetOnCorruption) {
          throw FormatException(
            'Stored payload length (${rawStored.length}) exceeds '
            'maxPayloadChars ($maxPayloadChars).',
          );
        }
      } else {
        try {
          final plaintext = decrypt != null ? decrypt!(rawStored) : rawStored;
          _loadFromJsonString(plaintext);
        } on Object {
          if (!resetOnCorruption) {
            rethrow;
          }
          _eventsBySlot.clear();
          _armsBySlot.clear();
          _sessionCounts.clear();
        }
      }
    }

    _initialized = true;
  }

  void _loadFromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('Root storage payload must be a JSON map.');
      }

      final eventsMap = decoded['eventsBySlot'];
      if (eventsMap is Map<String, Object?>) {
        for (final entry in eventsMap.entries) {
          final rawList = entry.value;
          if (rawList is List<Object?>) {
            final queue = ListQueue<InteractionEvent>();
            for (final item in rawList) {
              if (item is Map<String, Object?>) {
                queue.addLast(InteractionEvent.fromJson(item));
              }
            }
            while (queue.length > maxEventsPerSlot) {
              queue.removeLast();
            }
            if (queue.isNotEmpty) {
              _eventsBySlot[entry.key] = queue;
            }
          }
        }
      }

      final armsMap = decoded['armsBySlot'];
      if (armsMap is Map<String, Object?>) {
        for (final slotEntry in armsMap.entries) {
          final slotRaw = slotEntry.value;
          if (slotRaw is Map<String, Object?>) {
            final parsedArms = <String, ArmModelState>{};
            for (final armEntry in slotRaw.entries) {
              final armRaw = armEntry.value;
              if (armRaw is Map<String, Object?>) {
                parsedArms[armEntry.key] = ArmModelState.fromJson(armRaw);
              }
            }
            if (parsedArms.isNotEmpty) {
              _armsBySlot[slotEntry.key] = parsedArms;
            }
          }
        }
      }

      final sessionsMap = decoded['sessionCounts'];
      if (sessionsMap is Map<String, Object?>) {
        for (final entry in sessionsMap.entries) {
          final value = entry.value;
          if (value is int && value >= 0) {
            _sessionCounts[entry.key] = value;
          }
        }
      }
    } on Object {
      if (!resetOnCorruption) {
        rethrow;
      }
      _eventsBySlot.clear();
      _armsBySlot.clear();
      _sessionCounts.clear();
    }
  }

  void _persist() {
    final storage = _browserLocalStorage;
    if (storage == null) {
      return;
    }
    final plaintext = jsonEncode(<String, Object?>{
      'schemaVersion': currentSchemaVersion,
      'eventsBySlot': <String, Object?>{
        for (final entry in _eventsBySlot.entries)
          entry.key: entry.value.map((e) => e.toJson()).toList(growable: false),
      },
      'armsBySlot': <String, Object?>{
        for (final slotEntry in _armsBySlot.entries)
          slotEntry.key: <String, Object?>{
            for (final armEntry in slotEntry.value.entries)
              armEntry.key: armEntry.value.toJson(),
          },
      },
      'sessionCounts': _sessionCounts,
    });
    final payloadToWrite = encrypt != null ? encrypt!(plaintext) : plaintext;
    try {
      storage.setItem(storageKey, payloadToWrite);
    } on Object {
      // Gracefully ignore QuotaExceededError / Private Mode restrictions so
      // in-memory adaptation continues smoothly without crashing the app.
    }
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
    _persist();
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
    _persist();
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
    _persist();
    return next;
  }

  @override
  Future<void> clearSlot(String slotId) async {
    _ensureOpen();
    _eventsBySlot.remove(slotId);
    _armsBySlot.remove(slotId);
    _sessionCounts.remove(slotId);
    _persist();
  }

  @override
  Future<void> clearAll() async {
    _ensureOpen();
    _eventsBySlot.clear();
    _armsBySlot.clear();
    _sessionCounts.clear();
    try {
      _browserLocalStorage?.removeItem(storageKey);
    } on Object {
      // Ignore storage access errors in restricted browser contexts.
    }
  }
}
