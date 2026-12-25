import '../models/arm_model_state.dart';
import '../models/interaction_event.dart';
import 'storage_adapter.dart';

/// Web/non-IO stub for [LocalFileStorageAdapter].
///
/// File-backed persistence requires `dart:io` and is only available on native
/// platforms (Android, iOS, macOS, Windows, Linux). On Web, use
/// [InMemoryStorageAdapter] or implement a custom [StorageAdapter] backed by
/// browser storage (e.g. `localStorage` or `IndexedDB`).
class LocalFileStorageAdapter implements StorageAdapter {
  /// Throws [UnsupportedError] on platforms without `dart:io` (such as Web).
  LocalFileStorageAdapter({
    required this.file,
    this.maxEventsPerSlot = 500,
    this.maxFileSizeBytes = defaultMaxFileSizeBytes,
    this.resetOnCorruption = true,
    this.encrypt,
    this.decrypt,
  }) {
    throw UnsupportedError(
      'LocalFileStorageAdapter requires dart:io and is not supported on Web. '
      'Use InMemoryStorageAdapter or implement a custom StorageAdapter.',
    );
  }

  /// Default maximum readable storage file size (5 MiB).
  static const int defaultMaxFileSizeBytes = 5 * 1024 * 1024;

  /// Current on-disk JSON schema version.
  static const int currentSchemaVersion = 1;

  /// Target file placeholder on non-IO platforms.
  final Object file;

  /// Maximum number of [InteractionEvent]s retained per `slotId`.
  final int maxEventsPerSlot;

  /// Maximum readable file size in bytes enforced during [initialize].
  final int maxFileSizeBytes;

  /// Whether to recover cleanly with empty state if the file is corrupted.
  final bool resetOnCorruption;

  /// Optional encryption transform applied before writing to disk.
  final StoragePayloadTransform? encrypt;

  /// Optional decryption transform applied after reading from disk.
  final StoragePayloadTransform? decrypt;

  /// Whether [initialize] has completed and [close] has not been called.
  bool get isOpen => false;

  /// Returns the current size of the persisted file in bytes.
  Future<int> fileSizeBytes() => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<void> initialize() => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<void> close() => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<void> saveEvent(InteractionEvent event) => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<List<InteractionEvent>> getEvents(String slotId, {int? limit}) =>
      throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<void> saveArmState(ArmModelState state) => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<ArmModelState?> getArmState(String slotId, String itemId) =>
      throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<Map<String, ArmModelState>> getSlotArmStates(String slotId) =>
      throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<int> getSessionCount(String slotId) => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<int> incrementSessionCount(String slotId) => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<void> clearSlot(String slotId) => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );

  @override
  Future<void> clearAll() => throw UnsupportedError(
        'LocalFileStorageAdapter is not supported on Web.',
      );
}
