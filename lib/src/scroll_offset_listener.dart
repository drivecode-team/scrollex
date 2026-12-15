import 'dart:async';

import 'scroll_offset_notifier.dart';

/// Provides an affordance for listening to scroll offset changes.
///
/// This is an experimental API and is subject to change.
/// Behavior may be ill-defined in some cases.  Please file bugs.
abstract class ScrollOffsetListener {
  /// Stream of scroll offset deltas.
  ///
  /// This is a broadcast stream: any number of listeners may subscribe, also
  /// again after cancelling. Deltas emitted while nobody listens are dropped,
  /// so subscribe before the list scrolls if you add them up.
  Stream<double> get changes;

  /// Construct a ScrollOffsetListener.
  ///
  /// Set [recordProgrammaticScrolls] to false to skip the deltas of the
  /// cross-fade that [ItemScrollController.scrollTo] runs to reach an item
  /// that is not laid out. Deltas from an [ItemScrollController.scrollTo] to a
  /// laid-out item and from [ScrollOffsetController.animateScroll] are still
  /// reported.
  factory ScrollOffsetListener.create(
          {bool recordProgrammaticScrolls = true}) =>
      ScrollOffsetNotifier(
          recordProgrammaticScrolls: recordProgrammaticScrolls);
}
