## 1.0.3 – 2026-12-26

### Fixed
- `ScrollOffsetListener` keeps reporting after a `scrollTo` to an item far from the visible ones. Before, it stopped reporting, even when the user scrolled the list. After another such `scrollTo` it reported wrong deltas. On iOS and macOS, a far `scrollTo` to an item near the start or end can spring back. The deltas of that movement are now reported too, with either value of `recordProgrammaticScrolls`. Thanks to the fix proposed in [google/flutter.widgets#496](https://github.com/google/flutter.widgets/pull/496) (ankitkapoor2493).
- If you use `recordProgrammaticScrolls: false`, check code that treats every delta as a scroll by the user. This setting skips only the cross-fade of a `scrollTo` to a far item. After one, you now also receive the deltas of `animateScroll`, `jumpTo` and a `scrollTo` to a nearby item, which the bug hid.

## 1.0.2 – 2026-12-22

### Fixed
- The future of `scrollTo` always completes, without an error, also when a touch, `jumpTo` or another `scrollTo` interrupts the scroll, or when the list is removed. Before, it could wait forever, so code after `await scrollTo(...)` never ran ([google/flutter.widgets#171](https://github.com/google/flutter.widgets/issues/171), [google/flutter.widgets#408](https://github.com/google/flutter.widgets/issues/408)).
- When `scrollTo` calls overlap, the latest one decides where the list stops. Before, the list could stop at an earlier target. A list removed in the frame after a `scrollTo` that interrupted another one no longer throws ([google/flutter.widgets#70](https://github.com/google/flutter.widgets/issues/70)).
- An `ItemScrollController` or `ScrollOffsetController` passed to a new list while the old list is still mounted now drives the new list, and drives the old one again when the new one leaves. This covers an `Overlay`, an `AnimatedSwitcher`, a `Navigator` push and pop, a keyed swap, and lists inside the items of another list. Before, debug builds failed the `'_scrollableListState == null'` assertion and release builds detached the controller without a warning ([google/flutter.widgets#288](https://github.com/google/flutter.widgets/issues/288)). Thanks to the fixes proposed in [google/flutter.widgets#317](https://github.com/google/flutter.widgets/pull/317) (ioprea) and [google/flutter.widgets#512](https://github.com/google/flutter.widgets/pull/512) (hwkim1127).
- A `ScrollOffsetController` passed to the list on a rebuild is now attached to it. Before, `animateScroll` on the new controller failed.
- `jumpTo` and `scrollTo` called while `isAttached` is false throw a `StateError` that names `isAttached`, instead of a null check error or an assertion. `ScrollOffsetController.animateScroll` without a list returns a future that completes with a `StateError` ([google/flutter.widgets#291](https://github.com/google/flutter.widgets/issues/291), [google/flutter.widgets#408](https://github.com/google/flutter.widgets/issues/408)).

## 1.0.1 – 2026-12-22

### Fixed
- The list disposes the scroll controllers and notifiers it creates when it is removed, so widget tests with leak tracking turned on no longer report them. Leak tracking still reports an `ItemPositionsListener` that you create, because it has no `dispose` method yet.
- A `ListView` or another scroll view under the same `PageStorageKey` as the list no longer throws a type error when it restores its offset. The list now saves its position separately, so each widget restores its own position. As before, the list saves nothing when there is no `PageStorageKey` on it or above it.

## 1.0.0 – 2026-12-15

### Added
- First release as `scrollex`, the maintained successor of `scrollable_positioned_list` 0.3.8. To migrate, change the dependency and the import. The classes, parameters and defaults are the same, and the package depends only on the Flutter SDK.
- The `package:scrollex/scrollex.dart` library. It exports the same classes as `package:scrollex/scrollable_positioned_list.dart`. Files under `src/` are internal.

### Changed
- `ScrollOffsetListener.changes` is now a broadcast stream. Several listeners can subscribe, and deltas emitted while nobody listens are no longer buffered. If you add up the deltas, subscribe before the list first scrolls.

### Fixed
- `jumpTo`, `scrollTo` and `initialScrollIndex` clamp the index to the list bounds, and to 0 on an empty list, instead of calling `itemBuilder` with a negative index or failing an assertion ([google/flutter.widgets#287](https://github.com/google/flutter.widgets/issues/287), [google/flutter.widgets#504](https://github.com/google/flutter.widgets/issues/504), [google/flutter.widgets#112](https://github.com/google/flutter.widgets/issues/112), [google/flutter.widgets#121](https://github.com/google/flutter.widgets/issues/121)).
- The list works without a `PageStorage` ancestor, and ignores a value of another type stored under the same key instead of throwing ([google/flutter.widgets#110](https://github.com/google/flutter.widgets/issues/110), [google/flutter.widgets#514](https://github.com/google/flutter.widgets/issues/514)). Thanks to the fixes proposed in [google/flutter.widgets#484](https://github.com/google/flutter.widgets/pull/484) (mx1up) and [google/flutter.widgets#170](https://github.com/google/flutter.widgets/pull/170) (rignaneseleo).
- `itemPositions` lists the items sorted by index, in an unmodifiable list. Before, the order could change after a jump followed by a scroll back ([google/flutter.widgets#412](https://github.com/google/flutter.widgets/issues/412), [google/flutter.widgets#551](https://github.com/google/flutter.widgets/issues/551), [google/flutter.widgets#429](https://github.com/google/flutter.widgets/issues/429), [google/flutter.widgets#541](https://github.com/google/flutter.widgets/issues/541)).
- A list with no size along its scroll axis no longer computes NaN or infinite item positions, one possible source of the `Infinity or NaN toInt` error in the linked reports. `itemPositions` stays empty until the list has a size, and `scrollTo` jumps to the target instead of animating to an invalid offset ([google/flutter.widgets#274](https://github.com/google/flutter.widgets/issues/274), [google/flutter.widgets#493](https://github.com/google/flutter.widgets/issues/493)).
- The SDK constraints are correct: 0.3.8 allowed Flutter versions below 3.7 but did not compile on them. `scrollex` requires Dart 3.6 and Flutter 3.27 ([google/flutter.widgets#468](https://github.com/google/flutter.widgets/issues/468), [google/flutter.widgets#479](https://github.com/google/flutter.widgets/issues/479), [google/flutter.widgets#485](https://github.com/google/flutter.widgets/issues/485), [google/flutter.widgets#498](https://github.com/google/flutter.widgets/issues/498), [google/flutter.widgets#413](https://github.com/google/flutter.widgets/issues/413)).

# 0.3.8+1
* Migrate tests off deprecated APIs.
* Bump min Flutter version to 3.1.0.

# 0.3.8
* Add ScrollOffsetController to allow pixel-based changes in offset.
* Bump min sdk version to 2.15.0

# 0.3.7
* Add ScrollOffsetListener to allow listening to changes in scroll offset.

# 0.3.6
* Fix cache extents for horizontal lists
* scrollTo future doesn't complete until scrolling is done.

# 0.3.5
* Fix extraneous animation controller declaration in 0.3.4.

# 0.3.4
* Disposed the animation controller when disposing the scrollable list.

# 0.3.3
* Fix potential crash when reading from RenderBox.size.

# 0.3.2
* Re-apply Flutter framework bindings' null safety calls but set SDK
  constraints correctly to 2.12.0 instead.

# 0.3.1
* Reverts change from 0.3.0 where the Flutter version constraint should have
  been set to 2.12.0 instead of 2.10.5.

# 0.3.0
  * Move to Flutter version 2.10.5 and update dependencies' null safety calls.

# 0.2.3
  * Support shrink wrap.
# 0.2.2
  * Move dependencies from pre-release versions to released versions.

# 0.2.1
  * Fix crash on NaN or infinite offset.

# 0.2.0-nullsafety.0
  * Update to null safety.

# 0.1.10
  * Update the home page URL to fix
    [issue #190](https://github.com/google/flutter.widgets/issues/190).
  * Miscellaneous tweaks to the example.
  * Added documentation to address
    [issue #96](https://github.com/google/flutter.widgets/issues/96).
  * Miscellaneous other cleanup.
  * Restructured `_ScrollablePositionedListState` to try to simplify logic.
  * Fixed an issue with `ItemScrollController.scrollTo` where it could scroll to
    the wrong item if a non-zero `alignment` was specified and if the list was
    manually scrolled by dragging.

# 0.1.9
  * Fixed the example in `README.md`.  Fixes
    [issue #191](https://github.com/google/flutter.widgets/issues/191).
  * Made the example runnable with `flutter run`.  Fixes
    [issue #211](https://github.com/google/flutter.widgets/issues/211).
  * Updates to computation of semantic clip.
  * Smoother transition between views on long scrolls.
  * New controls over transition between views on long scrolls.

# 0.1.8
  * Set updateScheduled to false when short circuiting due to empty list.
    To fix https://github.com/google/flutter.widgets/issues/182.

# 0.1.7
  * Apply viewport dimensions in UnboundedRenderedViewport.performResize.
    To work around change in https://github.com/flutter/flutter/pull/61973
    causing breakage

# 0.1.6
  * Change to do local scroll (without a fade) whenever target item is found
    within the cache.
  * Added sdk constraints to the example.
  * Moved `itemScrollControllerDetachment` to
    `_ScrollablePositionedListState.deactivate`.

# 0.1.5

  * Added minCacheExtent to ScrollablePositionedList
  * Fixes the issue when item count updated from zero to one and `index` in
    `itemBuilder` becomes `-1`.  Fixes
    [issue #104](https://github.com/google/flutter.widgets/issues/104).

# 0.1.4

  *  itemBuilders should not be called with indices > itemCount - 1.  Fixes
     [issue #42](https://github.com/google/flutter.widgets/issues/42) and
     [issue #77](https://github.com/google/flutter.widgets/issues/77).

# 0.1.3

  * Don't build items when `itemCount` is 0. Fixes
    [issue #78](https://github.com/google/flutter.widgets/issues/78).

  * Fix typos in `README.md`.

# 0.1.2

  * Store scroll state in page storage to fix
    [issue #43](https://github.com/google/flutter.widgets/issues/43).

# 0.1.1

  * Fix padding for horizontal lists.

  * Add `ScrollablePositionedList.separated` constructor to complete
    [issue #34](https://github.com/google/flutter.widgets/issues/34).

  * Add `isAttached` method to `ItemScrollController`.

# 0.1.0

  * Properly bound `ScrollablePositionedList` to fix
    [issue #23](https://github.com/google/flutter.widgets/issues/23).

  * Allow `ScrollablePositionedList` alignment outside `[0..1]` to fix
    [issue #31](https://github.com/google/flutter.widgets/issues/31).

  * Moved `ScrollablePositionedList` example into `example` subdirectory.

# 0.0.1

* Added `ScrollablePositionedList`.
