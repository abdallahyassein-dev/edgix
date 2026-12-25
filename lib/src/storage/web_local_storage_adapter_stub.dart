import '../models/arm_model_state.dart';
import '../models/interaction_event.dart';
import 'storage_adapter.dart';

/// Non-Web stub for [WebLocalStorageAdapter].
///
/// Browser `localStorage` persistence is only available on Web targets
/// (`dart:js_interop`). On native platforms (Android, iOS, macOS, Windows,
/// Linux), use `LocalFileStorageAdapter` or `InMemoryStorageAdapter`.
class WebLocalStorageAdapter implements StorageAdapter {
  /// Throws [UnsupportedError] on non-Web platforms.
  WebLocalStorageAdapter({
    this.storageKey = defaultStorageKey,
    this.maxEventsPerSlot = 500,
    this.maxPayloadChars = defaultMaxPayloadChars,
    this.resetOnCorruption = true,
    this.encrypt,
    this.decrypt,
  }) {
    throw UnsupportedError(
      'WebLocalStorageAdapter is only supported on Web platforms. '
      'Use LocalFileStorageAdapter or InMemoryStorageAdapter on native platforms.',
    );
  }

  /// Default `window.localStorage` key used by Edgix.
  static const String defaultStorageKey = 'edgix_state_v1';

  /// Default maximum readable payload length (2M characters).
  static const int defaultMaxPayloadChars = 2 * 1024 * 1024;

  /// Current JSON schema version.
  static const int currentSchemaVersion = 1;

  /// Key used in `window.localStorage`.
  final String storageKey;

  /// Maximum number of [InteractionEvent]s retained per `slotId`.
  final int maxEventsPerSlot;

  /// Maximum readable payload length in characters enforced during [initialize].
  final int maxPayloadChars;

  /// Whether to recover cleanly with empty state if stored data is corrupted.
  final bool resetOnCorruption;

  /// Optional encryption transform applied before writing to `localStorage`.
  final StoragePayloadTransform? encrypt;

  /// Optional decryption transform applied after reading from `localStorage`.
  final StoragePayloadTransform? decrypt;

  /// Whether [initialize] has completed and [close] has not been called.
  bool get isOpen => false;

  @override
  Future<void> initialize() => throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<void> close() => throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<void> saveEvent(InteractionEvent event) => throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<List<InteractionEvent>> getEvents(String slotId, {int? limit}) =>
      throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<void> saveArmState(ArmModelState state) => throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<ArmModelState?> getArmState(String slotId, String itemId) =>
      throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<Map<String, ArmModelState>> getSlotArmStates(String slotId) =>
      throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<int> getSessionCount(String slotId) => throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<int> incrementSessionCount(String slotId) => throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<void> clearSlot(String slotId) => throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );

  @override
  Future<void> clearAll() => throw UnsupportedError(
        'WebLocalStorageAdapter is only supported on Web platforms.',
      );
}
