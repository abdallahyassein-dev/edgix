/// Pure Dart core entrypoint for the On-Device Edgix.
///
/// Contains zero Flutter imports so core math, Contextual Bandit policies,
/// feature encoding, and local storage can be tested and benchmarked directly
/// with standard `dart test` in milliseconds.
library;

export 'src/core/edgix_context_tracker.dart';
export 'src/core/edgix_engine.dart';
export 'src/core/bandit_policy.dart';
export 'src/core/context_feature_encoder.dart';
export 'src/core/epsilon_greedy_explorer.dart';
export 'src/core/lin_ucb_policy.dart';
export 'src/core/quick_back_detector.dart';
export 'src/core/reward_calculator.dart';
export 'src/math/matrix_ops.dart';
export 'src/models/edgix_config.dart';
export 'src/models/edgix_telemetry_event.dart';
export 'src/models/arm_model_state.dart';
export 'src/models/interaction_event.dart';
export 'src/models/user_context.dart';
export 'src/storage/in_memory_storage_adapter.dart';
export 'src/storage/local_file_storage_adapter.dart';
export 'src/storage/storage_adapter.dart';
export 'src/storage/web_local_storage_adapter.dart';
