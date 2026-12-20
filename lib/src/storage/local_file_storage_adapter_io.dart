import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import '../models/arm_model_state.dart';
import '../models/interaction_event.dart';
import 'storage_adapter.dart';

/// Persistent, zero-dependency on-device [StorageAdapter] backed by a local
/// JSON file with an in-memory read cache and atomic crash-safe writes.
///
/// Designed for the Edgix's core constraints:
/// - **Zero native binary overhead** (helps keep SDK size well under 2MB).
/// - **Sub-millisecond reads** after [initialize] (keeps inference under 10ms).
/// - **Crash-safe atomic persistence** via temp-file write + atomic rename,
///   serialized through an internal write queue to prevent race conditions.
/// - **Strict on-device privacy & hardening**: caps readable file size
///   ([maxFileSizeBytes]) to prevent OOM DoS and supports optional
///   [encrypt]/[decrypt] hooks for Fintech Encryption-at-Rest.
///
/// Supported on native platforms (`dart:io`: Android, iOS, macOS, Windows,
/// Linux). On Web, use [InMemoryStorageAdapter] or implement a custom
/// [StorageAdapter] backed by browser storage.
class LocalFileStorageAdapter implements StorageAdapter {
  /// Creates a [LocalFileStorageAdapter] persisting to [file].
  ///
  /// - [maxEventsPerSlot] caps stored telemetry per slot (oldest evicted first).
  /// - [maxFileSizeBytes] caps maximum readable file size on [initialize]
  ///   (defaults to 5MB) to protect against oversized/tampered files.
  /// - [resetOnCorruption]: when `true` (default), a corrupted, oversized, or
  ///   unreadable payload resets cleanly to empty state instead of crashing.
  /// - [encrypt] and [decrypt]: optional pair of hooks for Encryption-at-Rest
  ///   (both must be provided together if used).
  LocalFileStorageAdapter({
    required this.file,
    this.maxEventsPerSlot = 500,
    this.maxFileSizeBytes = defaultMaxFileSizeBytes,
    this.resetOnCorruption = true,
    this.encrypt,
    this.decrypt,
  }) : assert(maxEventsPerSlot > 0, 'maxEventsPerSlot must be positive') {
    if (maxFileSizeBytes <= 0) {
      throw ArgumentError.value(
        maxFileSizeBytes,
        'maxFileSizeBytes',
        'must be strictly positive',
      );
    }
    if ((encrypt == null) != (decrypt == null)) {
      throw ArgumentError(
        'Both encrypt and decrypt must be provided together, or both omitted.',
      );
    }
  }

  /// Default maximum readable storage file size (5 MiB).
  static const int defaultMaxFileSizeBytes = 5 * 1024 * 1024;

  /// Current on-disk JSON schema version.
  static const int currentSchemaVersion = 1;

  /// Target local file where SDK state is persisted.
  final File file;

  /// Maximum number of [InteractionEvent]s retained per `slotId`.
  final int maxEventsPerSlot;

  /// Maximum readable file size in bytes enforced during [initialize].
  final int maxFileSizeBytes;

  /// Whether to recover cleanly with empty state if the file contains invalid,
  /// oversized, or corrupted data.
  final bool resetOnCorruption;

  /// Optional encryption transform applied before writing to disk.
  final StoragePayloadTransform? encrypt;

  /// Optional decryption transform applied after reading from disk.
  final StoragePayloadTransform? decrypt;

  final Map<String, ListQueue<InteractionEvent>> _eventsBySlot =
      <String, ListQueue<InteractionEvent>>{};
  final Map<String, Map<String, ArmModelState>> _armsBySlot =
      <String, Map<String, ArmModelState>>{};
  final Map<String, int> _sessionCounts = <String, int>{};

  Future<void> _writeQueue = Future<void>.value();
  bool _initialized = false;
  bool _closed = false;

  /// Whether [initialize] has completed and [close] has not been called.
  bool get isOpen => _initialized && !_closed;

  /// Returns the current size of the persisted file in bytes (`0` if missing).
  Future<int> fileSizeBytes() async {
    if (!await file.exists()) {
      return 0;
    }
    return file.length();
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('LocalFileStorageAdapter has been closed.');
    }
    if (!_initialized) {
      throw StateError(
        'LocalFileStorageAdapter must be initialized before use. '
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

    if (await file.exists()) {
      final length = await file.length();
      if (length > maxFileSizeBytes) {
        if (!resetOnCorruption) {
          throw FormatException(
            'Storage file size ($length bytes) exceeds maxFileSizeBytes '
            '($maxFileSizeBytes bytes).',
          );
        }
      } else {
        final rawOnDisk = await file.readAsString();
        if (rawOnDisk.trim().isNotEmpty) {
          try {
            final plaintext = decrypt != null ? decrypt!(rawOnDisk) : rawOnDisk;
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

  /// Serializes the current in-memory snapshot and persists it atomically to
  /// disk using a temp file + rename inside [_writeQueue].
  Future<void> _persist() {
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

    final nextWrite = _writeQueue.then((_) async {
      final parent = file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final tempFile = File('${file.path}.tmp');
      await tempFile.writeAsString(payloadToWrite, flush: true);
      await tempFile.rename(file.path);
    });

    // Keep the queue alive even if a single write fails.
    _writeQueue = nextWrite.catchError((Object _) {});
    return nextWrite;
  }

  @override
  Future<void> close() async {
    await _writeQueue;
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
    await _persist();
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
    await _persist();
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
    await _persist();
    return next;
  }

  @override
  Future<void> clearSlot(String slotId) async {
    _ensureOpen();
    _eventsBySlot.remove(slotId);
    _armsBySlot.remove(slotId);
    _sessionCounts.remove(slotId);
    await _persist();
  }

  @override
  Future<void> clearAll() async {
    _ensureOpen();
    _eventsBySlot.clear();
    _armsBySlot.clear();
    _sessionCounts.clear();
    await _persist();
  }
}
