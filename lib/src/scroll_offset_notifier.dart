import 'dart:async';

import 'scroll_offset_listener.dart';

/// The [ScrollOffsetListener] created by [ScrollOffsetListener.create].
///
/// A [ScrollablePositionedList] adds the offset deltas of its scroll position
/// to [changeController], and they reach the listeners of [changes].
class ScrollOffsetNotifier implements ScrollOffsetListener {
  /// Whether deltas are also reported while the list cross-fades to a distant
  /// item during [ItemScrollController.scrollTo].
  ///
  /// See [ScrollOffsetListener.create].
  final bool recordProgrammaticScrolls;

  /// Creates a notifier with a broadcast [changes] stream.
  ScrollOffsetNotifier({this.recordProgrammaticScrolls = true});

  final _streamController = StreamController<double>.broadcast();

  @override
  Stream<double> get changes => _streamController.stream;

  /// The controller that the list adds the offset deltas to.
  ///
  /// It is a broadcast controller: events added while [changes] has no
  /// listener are dropped.
  StreamController get changeController => _streamController;

  /// Closes [changes], so its listeners receive a done event.
  ///
  /// The list never calls this. Call it only when no list uses this listener
  /// any more: a list that scrolls afterwards throws a [StateError] when it
  /// adds its delta.
  void dispose() {
    _streamController.close();
  }
}
