// Copyright 2019 The Fuchsia Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import '../scrollable_positioned_list.dart';

import 'item_positions_notifier.dart';
import 'positioned_list.dart';
import 'post_mount_callback.dart';
import 'scroll_offset_notifier.dart';

/// Number of screens to scroll when scrolling a long distance.
const int _screenScrollCount = 2;

/// A scrollable list of widgets similar to [ListView], except scroll control
/// and position reporting is based on index rather than pixel offset.
///
/// [ScrollablePositionedList] lays out children in the same way as [ListView].
///
/// The list can be displayed with the item at [initialScrollIndex] positioned
/// at a particular [initialAlignment].
///
/// The [itemScrollController] can be used to scroll or jump to particular items
/// in the list.  The [itemPositionsNotifier] can be used to get a list of items
/// currently laid out by the list.
///
/// The [scrollOffsetListener] can be used to get updates about scroll position
/// changes.
///
/// When there is a [PageStorage] ancestor and a [PageStorageKey] on the list
/// or one of its ancestors, the list saves its first visible item there and
/// restores it when the list is created again, for example after switching
/// back to a tab. Otherwise the list works the same but always starts at
/// [initialScrollIndex].
///
/// All other parameters are the same as specified in [ListView].
class ScrollablePositionedList extends StatefulWidget {
  /// Create a [ScrollablePositionedList] whose items are provided by
  /// [itemBuilder].
  const ScrollablePositionedList.builder({
    required this.itemCount,
    required this.itemBuilder,
    super.key,
    this.itemScrollController,
    this.shrinkWrap = false,
    ItemPositionsListener? itemPositionsListener,
    this.scrollOffsetController,
    ScrollOffsetListener? scrollOffsetListener,
    this.initialScrollIndex = 0,
    this.initialAlignment = 0,
    this.scrollDirection = Axis.vertical,
    this.reverse = false,
    this.physics,
    this.semanticChildCount,
    this.padding,
    this.addSemanticIndexes = true,
    this.addAutomaticKeepAlives = true,
    this.addRepaintBoundaries = true,
    this.minCacheExtent,
  })  : itemPositionsNotifier = itemPositionsListener as ItemPositionsNotifier?,
        scrollOffsetNotifier = scrollOffsetListener as ScrollOffsetNotifier?,
        separatorBuilder = null;

  /// Create a [ScrollablePositionedList] whose items are provided by
  /// [itemBuilder] and separators provided by [separatorBuilder].
  const ScrollablePositionedList.separated({
    required this.itemCount,
    required this.itemBuilder,
    required this.separatorBuilder,
    super.key,
    this.shrinkWrap = false,
    this.itemScrollController,
    ItemPositionsListener? itemPositionsListener,
    this.scrollOffsetController,
    ScrollOffsetListener? scrollOffsetListener,
    this.initialScrollIndex = 0,
    this.initialAlignment = 0,
    this.scrollDirection = Axis.vertical,
    this.reverse = false,
    this.physics,
    this.semanticChildCount,
    this.padding,
    this.addSemanticIndexes = true,
    this.addAutomaticKeepAlives = true,
    this.addRepaintBoundaries = true,
    this.minCacheExtent,
  })  : itemPositionsNotifier = itemPositionsListener as ItemPositionsNotifier?,
        scrollOffsetNotifier = scrollOffsetListener as ScrollOffsetNotifier?;

  /// Number of items the [itemBuilder] can produce.
  final int itemCount;

  /// Called to build children for the list with
  /// 0 <= index < itemCount.
  final IndexedWidgetBuilder itemBuilder;

  /// Called to build separators for between each item in the list.
  /// Called with 0 <= index < itemCount - 1.
  final IndexedWidgetBuilder? separatorBuilder;

  /// Controller for jumping or scrolling to an item.
  final ItemScrollController? itemScrollController;

  /// Notifier that reports the items laid out in the list after each frame.
  final ItemPositionsNotifier? itemPositionsNotifier;

  /// Controller for scrolling the list by a number of pixels relative to its
  /// current position.
  ///
  /// See [ScrollOffsetController], which is experimental.
  final ScrollOffsetController? scrollOffsetController;

  /// Notifier that reports the changes to the scroll offset.
  final ScrollOffsetNotifier? scrollOffsetNotifier;

  /// Index of an item to initially align within the viewport.
  ///
  /// An index outside the list is clamped to the nearest item: below 0 to the
  /// first item, past the end to the last one. On an empty list it is 0.
  final int initialScrollIndex;

  /// Determines where the leading edge of the item at [initialScrollIndex]
  /// should be placed.
  ///
  /// See [ItemScrollController.jumpTo] for an explanation of alignment.
  final double initialAlignment;

  /// The axis along which the scroll view scrolls.
  ///
  /// Defaults to [Axis.vertical].
  final Axis scrollDirection;

  /// Whether the view scrolls in the reading direction.
  ///
  /// Defaults to false.
  ///
  /// See [ScrollView.reverse].
  final bool reverse;

  /// Whether the extent of the scroll view in the [scrollDirection] should be
  /// determined by the contents being viewed.
  ///
  /// Defaults to false.
  ///
  /// See [ScrollView.shrinkWrap].
  final bool shrinkWrap;

  /// How the scroll view should respond to user input.
  ///
  /// For example, determines how the scroll view continues to animate after the
  /// user stops dragging the scroll view.
  ///
  /// See [ScrollView.physics].
  final ScrollPhysics? physics;

  /// The number of children that will contribute semantic information.
  ///
  /// See [ScrollView.semanticChildCount] for more information.
  final int? semanticChildCount;

  /// The amount of space by which to inset the children.
  final EdgeInsets? padding;

  /// Whether to wrap each child in an [IndexedSemantics].
  ///
  /// See [SliverChildBuilderDelegate.addSemanticIndexes].
  final bool addSemanticIndexes;

  /// Whether to wrap each child in an [AutomaticKeepAlive].
  ///
  /// See [SliverChildBuilderDelegate.addAutomaticKeepAlives].
  final bool addAutomaticKeepAlives;

  /// Whether to wrap each child in a [RepaintBoundary].
  ///
  /// See [SliverChildBuilderDelegate.addRepaintBoundaries].
  final bool addRepaintBoundaries;

  /// The minimum cache extent used by the underlying scroll lists.
  ///
  /// Each list caches items in logical pixels before and after its visible
  /// area: the larger of [minCacheExtent] and twice the main-axis extent of
  /// the space available to the list.
  ///
  /// Note that the [ScrollablePositionedList] uses two lists to simulate long
  /// scrolls, so using the [ItemScrollController.scrollTo] method may result
  /// in builds of widgets that would otherwise already be built in the
  /// cache extent.
  final double? minCacheExtent;

  @override
  State<StatefulWidget> createState() => _ScrollablePositionedListState();
}

/// Controller to jump or scroll to a particular position in a
/// [ScrollablePositionedList].
class ItemScrollController {
  /// Whether any ScrollablePositionedList objects are attached to this object.
  ///
  /// If `false`, then [jumpTo] and [scrollTo] must not be called. If several
  /// mounted lists use this controller, it drives the one that started using
  /// it most recently.
  bool get isAttached => _attachedLists.isNotEmpty;

  final _attachedLists = _AttachedLists();

  _ScrollablePositionedListState? get _scrollableListState =>
      _attachedLists.current;

  /// Immediately, without animation, reconfigure the list so that the item at
  /// [index]'s leading edge is at the given [alignment].
  ///
  /// The [alignment] specifies the desired position for the leading edge of the
  /// item.  The [alignment] is expected to be a value in the range \[0.0, 1.0\]
  /// and represents a proportion along the main axis of the viewport.
  ///
  /// For a vertically scrolling view that is not reversed:
  /// * 0 aligns the top edge of the item with the top edge of the view.
  /// * 1 aligns the top edge of the item with the bottom of the view.
  /// * 0.5 aligns the top edge of the item with the center of the view.
  ///
  /// For a horizontally scrolling view that is not reversed:
  /// * 0 aligns the left edge of the item with the left edge of the view
  /// * 1 aligns the left edge of the item with the right edge of the view.
  /// * 0.5 aligns the left edge of the item with the center of the view.
  ///
  /// An [index] outside the list is clamped to the nearest item: below 0 to
  /// the first item, past the end to the last one. On an empty list the target
  /// is 0.
  ///
  /// Throws a [StateError] if [isAttached] is false.
  void jumpTo({required int index, double alignment = 0}) {
    _attachedState('jumpTo')._jumpTo(index: index, alignment: alignment);
  }

  /// Animate the list over [duration] using the given [curve] such that the
  /// item at [index] ends up with its leading edge at the given [alignment].
  /// See [jumpTo] for an explanation of alignment.
  ///
  /// An [index] outside the list is clamped to the nearest item: below 0 to
  /// the first item, past the end to the last one. On an empty list the target
  /// is 0.
  ///
  /// The [duration] must be greater than 0; otherwise, use [jumpTo].
  ///
  /// When item position is not available, because it's too far, the scroll
  /// is composed into three phases:
  ///
  ///  1. The currently displayed list view starts scrolling.
  ///  2. Another list view, which scrolls with the same speed, fades over the
  ///     first one and shows items that are close to the scroll target.
  ///  3. The second list view scrolls and stops on the target.
  ///
  /// The [opacityAnimationWeights] can be used to apply custom weights to these
  /// three stages of this animation. The default weights, `[40, 20, 40]`, are
  /// good with default [Curves.linear].  Different weights might be better for
  /// other cases.  For example, if you use [Curves.easeOut], consider setting
  /// [opacityAnimationWeights] to `[20, 20, 60]`.
  ///
  /// See [TweenSequenceItem.weight] for more info.
  ///
  /// The returned future completes when the scroll ends, when it is
  /// interrupted (by a touch, [jumpTo] or a newer [scrollTo]) or when the list
  /// is removed. It never completes with an error. When [scrollTo] calls
  /// overlap, the latest one decides where the list stops.
  ///
  /// Throws a [StateError] if [isAttached] is false.
  Future<void> scrollTo({
    required int index,
    double alignment = 0,
    required Duration duration,
    Curve curve = Curves.linear,
    List<double> opacityAnimationWeights = const [40, 20, 40],
  }) {
    final scrollableListState = _attachedState('scrollTo');
    assert(opacityAnimationWeights.length == 3);
    assert(duration > Duration.zero);
    return scrollableListState._scrollTo(
      index: index,
      alignment: alignment,
      duration: duration,
      curve: curve,
      opacityAnimationWeights: opacityAnimationWeights,
    );
  }

  // A call made before the list is built, for example from a parent's
  // initState (google/flutter.widgets#291), gets an error that says what to
  // do instead of a null check failure.
  _ScrollablePositionedListState _attachedState(String method) =>
      _scrollableListState ??
      (throw StateError(
        'ItemScrollController.$method was called while no '
        'ScrollablePositionedList uses this controller (isAttached is false). '
        'Pass the controller to a mounted list and call $method after the '
        'first frame, for example from a post-frame callback, or check '
        'isAttached first.',
      ));

  void _attach(_ScrollablePositionedListState scrollableListState) =>
      _attachedLists.attach(scrollableListState);

  void _detach(_ScrollablePositionedListState scrollableListState) =>
      _attachedLists.detach(scrollableListState);
}

/// Controller to scroll a certain number of pixels relative to the current
/// scroll offset.
///
/// Scrolls [offset] pixels relative to the current scroll offset. [offset] can
/// be positive or negative.
///
/// This is an experimental API and is subject to change.
/// Behavior may be ill-defined in some cases.  Please file bugs.
class ScrollOffsetController {
  /// Animates the list by [offset] logical pixels from its current scroll
  /// position over [duration], using [curve].
  ///
  /// The [offset] is relative to the current position, not an absolute scroll
  /// offset. Positive values scroll towards higher item indices and negative
  /// values towards lower ones, also when [ScrollablePositionedList.reverse]
  /// is true.
  ///
  /// The returned future completes when the animation ends, including when it
  /// is interrupted, for example by the user touching the list. With clamping
  /// physics the animation stops at the start or end of the list; with physics
  /// that allow overscroll, such as [BouncingScrollPhysics], it can run past
  /// the edge and then spring back. See [ScrollPosition.animateTo].
  ///
  /// Must only be called while this controller is attached, that is, passed as
  /// [ScrollablePositionedList.scrollOffsetController] to a mounted list.
  /// Otherwise the returned future completes with a [StateError].
  Future<void> animateScroll(
      {required double offset,
      required Duration duration,
      Curve curve = Curves.linear}) async {
    final scrollableListState = _scrollableListState;
    if (scrollableListState == null) {
      throw StateError(
        'ScrollOffsetController.animateScroll was called while no '
        'ScrollablePositionedList uses this controller. Pass it as '
        'scrollOffsetController to a mounted list first.',
      );
    }
    final currentPosition = scrollableListState.primary.scrollController.offset;
    final newPosition = currentPosition + offset;
    await scrollableListState.primary.scrollController.animateTo(
      newPosition,
      duration: duration,
      curve: curve,
    );
  }

  final _attachedLists = _AttachedLists();

  _ScrollablePositionedListState? get _scrollableListState =>
      _attachedLists.current;

  void _attach(_ScrollablePositionedListState scrollableListState) =>
      _attachedLists.attach(scrollableListState);

  void _detach(_ScrollablePositionedListState scrollableListState) =>
      _attachedLists.detach(scrollableListState);
}

// The lists that use a controller, oldest first. A list that replaces another
// one (a keyed swap, an AnimatedSwitcher, an Overlay entry, a pushed route)
// attaches before the old one deactivates, so the controller drives the most
// recent list and returns to the previous one when the most recent one leaves.
class _AttachedLists {
  final _states = <_ScrollablePositionedListState>[];

  bool get isNotEmpty => _states.isNotEmpty;

  _ScrollablePositionedListState? get current =>
      _states.isEmpty ? null : _states.last;

  void attach(_ScrollablePositionedListState state) => _states
    ..remove(state)
    ..add(state);

  void detach(_ScrollablePositionedListState state) => _states.remove(state);
}

class _ScrollablePositionedListState extends State<ScrollablePositionedList>
    with TickerProviderStateMixin {
  /// Details for the primary (active) [ListView].
  var primary = _ListDisplayDetails(const ValueKey('Ping'));

  /// Details for the secondary (transitional) [ListView] that is temporarily
  /// shown when scrolling a long distance.
  var secondary = _ListDisplayDetails(const ValueKey('Pong'));

  final opacity = ProxyAnimation(const AlwaysStoppedAnimation<double>(0));

  void Function() startAnimationCallback = () {};

  bool _isTransitioning = false;

  // Whether the last build included the secondary list. While its element is
  // in the tree, a new far scroll cannot start: the element is kept, so its
  // PostMountCallback does not run again.
  bool _secondaryBuilt = false;

  // Incremented by every jumpTo and scrollTo, so that a scroll started after
  // a frame can tell whether a newer call replaced it.
  int _latestRequest = 0;

  _FarScroll? _farScroll;

  AnimationController? _animationController;

  double previousOffset = 0;

  @override
  void initState() {
    super.initState();
    final storageIdentifier = _PositionStorageIdentifier.maybeOf(context);
    final storedPosition = storageIdentifier == null
        ? null
        : PageStorage.maybeOf(context)
            ?.readState(context, identifier: storageIdentifier);
    final initialPosition =
        storedPosition is ItemPosition ? storedPosition : null;
    primary.target =
        _clampIndex(initialPosition?.index ?? widget.initialScrollIndex);
    primary.alignment =
        initialPosition?.itemLeadingEdge ?? widget.initialAlignment;
    widget.itemScrollController?._attach(this);
    widget.scrollOffsetController?._attach(this);
    primary.itemPositionsNotifier.itemPositions.addListener(_updatePositions);
    secondary.itemPositionsNotifier.itemPositions.addListener(_updatePositions);
    primary.scrollController.addListener(_reportScrollOffsetChange);
  }

  @override
  void activate() {
    super.activate();
    widget.itemScrollController?._attach(this);
    widget.scrollOffsetController?._attach(this);
  }

  @override
  void deactivate() {
    widget.itemScrollController?._detach(this);
    widget.scrollOffsetController?._detach(this);
    super.deactivate();
  }

  @override
  void dispose() {
    _farScroll?.complete();
    _farScroll = null;
    primary.scrollController.removeListener(_reportScrollOffsetChange);
    for (final details in [primary, secondary]) {
      details.itemPositionsNotifier.itemPositions
          .removeListener(_updatePositions);
      details.dispose();
    }
    _animationController?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ScrollablePositionedList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(
        oldWidget.itemScrollController, widget.itemScrollController)) {
      oldWidget.itemScrollController?._detach(this);
      widget.itemScrollController?._attach(this);
    }
    if (!identical(
        oldWidget.scrollOffsetController, widget.scrollOffsetController)) {
      oldWidget.scrollOffsetController?._detach(this);
      widget.scrollOffsetController?._attach(this);
    }

    primary.target = _clampIndex(primary.target);
    secondary.target = _clampIndex(secondary.target);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cacheExtent = _cacheExtent(constraints);
        _secondaryBuilt = _isTransitioning;
        return Listener(
          onPointerDown: (_) => _stopScroll(canceled: true),
          child: Stack(
            children: <Widget>[
              _buildPositionedList(
                primary,
                cacheExtent: cacheExtent,
                opacity: ReverseAnimation(opacity),
                onNotification: (_) => _isTransitioning,
              ),
              if (_isTransitioning)
                _buildPositionedList(
                  secondary,
                  cacheExtent: cacheExtent,
                  opacity: opacity,
                  onNotification: (_) => false,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPositionedList(
    _ListDisplayDetails details, {
    required double cacheExtent,
    required Animation<double> opacity,
    required NotificationListenerCallback<ScrollNotification> onNotification,
  }) =>
      PostMountCallback(
        key: details.key,
        callback: startAnimationCallback,
        child: FadeTransition(
          opacity: opacity,
          child: NotificationListener<ScrollNotification>(
            onNotification: onNotification,
            child: PositionedList(
              itemBuilder: widget.itemBuilder,
              separatorBuilder: widget.separatorBuilder,
              itemCount: widget.itemCount,
              positionedIndex: details.target,
              controller: details.scrollController,
              itemPositionsNotifier: details.itemPositionsNotifier,
              scrollDirection: widget.scrollDirection,
              reverse: widget.reverse,
              cacheExtent: cacheExtent,
              alignment: details.alignment,
              physics: widget.physics,
              shrinkWrap: widget.shrinkWrap,
              addSemanticIndexes: widget.addSemanticIndexes,
              semanticChildCount: widget.semanticChildCount,
              padding: widget.padding,
              addAutomaticKeepAlives: widget.addAutomaticKeepAlives,
              addRepaintBoundaries: widget.addRepaintBoundaries,
            ),
          ),
        ),
      );

  double _cacheExtent(BoxConstraints constraints) => max(
        (widget.scrollDirection == Axis.vertical
                ? constraints.maxHeight
                : constraints.maxWidth) *
            _screenScrollCount,
        widget.minCacheExtent ?? 0,
      );

  int _clampIndex(int index) =>
      widget.itemCount == 0 ? 0 : index.clamp(0, widget.itemCount - 1);

  void _jumpTo({required int index, required double alignment}) {
    _latestRequest++;
    _stopScroll(canceled: true);
    index = _clampIndex(index);
    setState(() {
      primary.scrollController.jumpTo(0);
      primary.target = index;
      primary.alignment = alignment;
    });
  }

  Future<void> _scrollTo({
    required int index,
    required double alignment,
    required Duration duration,
    Curve curve = Curves.linear,
    required List<double> opacityAnimationWeights,
  }) async {
    final request = ++_latestRequest;
    if (_isTransitioning) {
      _stopScroll(canceled: true);
      await _startAfterFrame(
        request,
        () => _startScroll(
          request: request,
          index: index,
          alignment: alignment,
          duration: duration,
          curve: curve,
          opacityAnimationWeights: opacityAnimationWeights,
        ),
      );
    } else {
      await _startScroll(
        request: request,
        index: index,
        alignment: alignment,
        duration: duration,
        curve: curve,
        opacityAnimationWeights: opacityAnimationWeights,
      );
    }
  }

  ItemPosition? _primaryPositionOf(int index) {
    for (final position in primary.itemPositionsNotifier.itemPositions.value) {
      if (position.index == index) return position;
    }
    return null;
  }

  Future<void> _startScroll({
    required int request,
    required int index,
    required double alignment,
    required Duration duration,
    Curve curve = Curves.linear,
    required List<double> opacityAnimationWeights,
  }) async {
    // Clamped here, not in _scrollTo: a start deferred to the next frame must
    // use the item count of that frame.
    index = _clampIndex(index);
    final viewportDimension =
        primary.scrollController.position.viewportDimension;
    if (!viewportDimension.isFinite || viewportDimension <= 0) {
      // With no size there is nothing to animate; jump so that the target is
      // shown once the list has a size.
      _jumpTo(index: index, alignment: alignment);
      return;
    }
    final direction = index > primary.target ? 1 : -1;
    final itemPosition = _primaryPositionOf(index);
    if (itemPosition != null) {
      // Scroll directly.
      final localScrollAmount = itemPosition.itemLeadingEdge *
          primary.scrollController.position.viewportDimension;
      await primary.scrollController.animateTo(
          primary.scrollController.offset +
              localScrollAmount -
              alignment * primary.scrollController.position.viewportDimension,
          duration: duration,
          curve: curve);
    } else {
      if (_secondaryBuilt) {
        // The secondary list is gone from the tree only after the next frame;
        // until then its element would be kept instead of mounted, and the
        // cross-fade would never start.
        await _startAfterFrame(
          request,
          () => _startScroll(
            request: request,
            index: index,
            alignment: alignment,
            duration: duration,
            curve: curve,
            opacityAnimationWeights: opacityAnimationWeights,
          ),
        );
        return;
      }
      final scrollAmount = _screenScrollCount *
          primary.scrollController.position.viewportDimension;
      final farScroll = _farScroll = _FarScroll();
      startAnimationCallback = () {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (!identical(_farScroll, farScroll) || farScroll.isStarted) return;
          startAnimationCallback = () {};
          _animationController?.dispose();
          final animationController =
              AnimationController(vsync: this, duration: duration)..forward();
          _animationController = animationController;
          opacity.parent = _opacityAnimation(opacityAnimationWeights)
              .animate(animationController);
          secondary.scrollController.jumpTo(-direction *
              (_screenScrollCount *
                      primary.scrollController.position.viewportDimension -
                  alignment *
                      secondary.scrollController.position.viewportDimension));
          // Scroll notifications reach ancestors synchronously, and a listener
          // there may already have stopped this scroll with a newer call.
          if (!identical(_farScroll, farScroll)) return;

          final primaryScroll = primary.scrollController.animateTo(
              primary.scrollController.offset + direction * scrollAmount,
              duration: duration,
              curve: curve);
          final secondaryScroll = secondary.scrollController
              .animateTo(0, duration: duration, curve: curve);
          farScroll.complete(primaryScroll, secondaryScroll);
        });
      };
      setState(() {
        secondary.target = index;
        secondary.alignment = alignment;
        _isTransitioning = true;
      });
      await Future.wait<void>([farScroll.start.future, farScroll.end.future]);
      // A newer call or the removal of the list has already stopped this
      // scroll, and may have started another one.
      if (!identical(_farScroll, farScroll)) return;
      _farScroll = null;
      _stopScroll();
    }
  }

  // Runs [start] after the next frame, unless the list is gone or a newer
  // jumpTo or scrollTo has replaced [request] by then.
  Future<void> _startAfterFrame(int request, Future<void> Function() start) {
    final done = Completer<void>();
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      if (mounted && request == _latestRequest) await start();
      done.complete();
    });
    return done.future;
  }

  void _stopScroll({bool canceled = false}) {
    if (canceled) {
      // A far scroll stopped before its cross-fade started has no animation
      // that would complete its future.
      _farScroll?.complete();
      _farScroll = null;
      startAnimationCallback = () {};
    }
    if (!_isTransitioning) {
      return;
    }

    if (canceled) {
      if (primary.scrollController.hasClients) {
        primary.scrollController.jumpTo(primary.scrollController.offset);
      }
      if (secondary.scrollController.hasClients) {
        secondary.scrollController.jumpTo(secondary.scrollController.offset);
      }
    }

    if (mounted) {
      setState(() {
        if (opacity.value >= 0.5) {
          // Secondary [ListView] is more visible than the primary; make it the
          // new primary.
          _swapLists();
        }
        _isTransitioning = false;
        opacity.parent = const AlwaysStoppedAnimation<double>(0);
      });
    }
  }

  void _swapLists() {
    primary.scrollController.removeListener(_reportScrollOffsetChange);
    final oldPrimary = primary;
    primary = secondary;
    secondary = oldPrimary;
    primary.scrollController.addListener(_reportScrollOffsetChange);
    // The offsets of the two lists are unrelated, so the next delta must not
    // compare them. After a build error the new primary list can have no scroll
    // position; the next one starts at 0.
    previousOffset = primary.scrollController.hasClients
        ? primary.scrollController.offset
        : 0;
  }

  Animatable<double> _opacityAnimation(List<double> opacityAnimationWeights) {
    final startOpacity = 0.0;
    final endOpacity = 1.0;
    return TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
          tween: ConstantTween<double>(startOpacity),
          weight: opacityAnimationWeights[0]),
      TweenSequenceItem<double>(
          tween: Tween<double>(begin: startOpacity, end: endOpacity),
          weight: opacityAnimationWeights[1]),
      TweenSequenceItem<double>(
          tween: ConstantTween<double>(endOpacity),
          weight: opacityAnimationWeights[2]),
    ]);
  }

  void _updatePositions() {
    final itemPositions = List<ItemPosition>.unmodifiable(
      primary.itemPositionsNotifier.itemPositions.value
          .where((ItemPosition position) =>
              position.itemLeadingEdge < 1 && position.itemTrailingEdge > 0)
          .toList()
        ..sort((a, b) => a.index.compareTo(b.index)),
    );
    final storageIdentifier = itemPositions.isEmpty
        ? null
        : _PositionStorageIdentifier.maybeOf(context);
    if (storageIdentifier != null) {
      PageStorage.maybeOf(context)?.writeState(
          context,
          itemPositions.reduce((value, element) =>
              value.itemLeadingEdge < element.itemLeadingEdge
                  ? value
                  : element),
          identifier: storageIdentifier);
    }
    widget.itemPositionsNotifier?.itemPositions.value = itemPositions;
  }

  void _reportScrollOffsetChange() {
    final currentOffset = primary.scrollController.offset;
    final offsetChange = currentOffset - previousOffset;
    previousOffset = currentOffset;
    if (!_isTransitioning |
        (widget.scrollOffsetNotifier?.recordProgrammaticScrolls ?? false)) {
      widget.scrollOffsetNotifier?.changeController.add(offsetChange);
    }
  }
}

// The far scroll whose cross-fade the list runs or is about to start.
class _FarScroll {
  final start = Completer<void>();
  final end = Completer<void>();

  bool get isStarted => start.isCompleted;

  void complete([Future<void>? primaryScroll, Future<void>? secondaryScroll]) {
    if (!start.isCompleted) start.complete(primaryScroll);
    if (!end.isCompleted) end.complete(secondaryScroll);
  }
}

class _ListDisplayDetails {
  _ListDisplayDetails(this.key);

  final itemPositionsNotifier = ItemPositionsNotifier();
  final scrollController = ScrollController(keepScrollOffset: false);

  /// The index of the item to scroll to.
  int target = 0;

  /// The desired alignment for [target].
  ///
  /// See [ItemScrollController.jumpTo] for an explanation of alignment.
  double alignment = 0;

  final Key key;

  void dispose() {
    itemPositionsNotifier.itemPositions.dispose();
    scrollController.dispose();
  }
}

// The key path under which the list keeps its position in [PageStorage]: the
// [PageStorageKey]s that [PageStorageBucket] would collect for the context.
// A [ListView] stores its scroll offset under the same keys, so the list uses
// its own identifier type to keep the two values apart.
@immutable
class _PositionStorageIdentifier {
  const _PositionStorageIdentifier(this.keys);

  // Returns null when no [PageStorageKey] is on the path, where
  // [PageStorageBucket] does not store a value for the context either.
  static _PositionStorageIdentifier? maybeOf(BuildContext context) {
    final keys = <PageStorageKey<dynamic>>[];
    bool addKey(Widget widget) {
      final key = widget.key;
      if (key is PageStorageKey) keys.add(key);
      return widget is! PageStorage;
    }

    if (addKey(context.widget)) {
      context.visitAncestorElements((element) => addKey(element.widget));
    }
    return keys.isEmpty ? null : _PositionStorageIdentifier(keys);
  }

  final List<PageStorageKey<dynamic>> keys;

  @override
  bool operator ==(Object other) =>
      other is _PositionStorageIdentifier && listEquals(other.keys, keys);

  @override
  int get hashCode => Object.hashAll(keys);
}
