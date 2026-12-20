import 'package:flutter/widgets.dart';

/// Represents a single UI candidate managed by an [EdgixSlot].
class EdgixItem {
  /// Creates an [EdgixItem] with a stable unique [id] and its [widget].
  const EdgixItem({required this.id, required this.widget});

  /// Stable identifier used by the bandit engine and guardrails (e.g. `pinnedIds`).
  final String id;

  /// The widget rendered for this candidate item.
  final Widget widget;
}
