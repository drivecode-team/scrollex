# scrollex

[![pub package](https://img.shields.io/pub/v/scrollex.svg)](https://pub.dev/packages/scrollex) ![license: BSD-3-Clause](https://img.shields.io/badge/license-BSD--3--Clause-blue.svg)

A Flutter list that jumps or scrolls to any item by its index and tells you which items are visible.

## Why this package

`scrollex` is the maintained successor of [scrollable_positioned_list](https://pub.dev/packages/scrollable_positioned_list), which has had no release since 0.3.8 in May 2023 and whose repository is archived. It keeps the same API and has no dependencies beyond the Flutter SDK. It fixes crashes on out-of-range indexes and without a `PageStorage`, and invalid item positions on zero-size lists.

## What's New

### 1.0.3

- `ScrollOffsetListener` keeps reporting after a `scrollTo` to an item far from the visible ones. If you use `recordProgrammaticScrolls: false`, read [Fixed in 1.0.3](#fixed-in-103).

### 1.0.2

- `await scrollTo(...)` always finishes, also after a touch, a `jumpTo` or another `scrollTo`, or when the list is removed. When `scrollTo` calls overlap, the latest one decides where the list stops: see [Fixed in 1.0.2](#fixed-in-102).
- A controller keeps working when a new list takes it before the old one leaves, for example in an `Overlay`, an `AnimatedSwitcher` or after a `Navigator` push.
- `jumpTo` or `scrollTo` called before the list is built throws a `StateError` that names `isAttached`.

### 1.0.1

- The list disposes the controllers and notifiers it creates, so widget tests with leak tracking no longer report them. An `ItemPositionsListener` you create is still reported: see [Known issues](#known-issues).
- A `ListView` under the same `PageStorageKey` as the list no longer throws a type error: see [Fixed in 1.0.1](#fixed-in-101).

### 1.0.0

- First release as `scrollex`, for Dart 3.6 and Flutter 3.27 or later. To switch, change the dependency and the import: see [Migration](#migration-from-scrollable_positioned_list).
- `jumpTo`, `scrollTo` and `initialScrollIndex` no longer crash on a negative index or an empty list. A list of zero size no longer computes invalid item positions.
- The list no longer crashes without a `PageStorage` above it, for example in an `Overlay` or a widget test.
- `itemPositions` now lists the items in index order.
- `ScrollOffsetListener.changes` is now a broadcast stream: see [Changed in 1.0.0](#changed-in-100).

See the [CHANGELOG](CHANGELOG.md) for the full list.

## Installation

```yaml
dependencies:
  scrollex: ^1.0.3
```

```dart
import 'package:scrollex/scrollex.dart';
```

Your app needs Dart 3.6 and Flutter 3.27 or later.

## Migration from scrollable_positioned_list

1. In `pubspec.yaml`, replace the dependency:

   ```yaml
   dependencies:
     # was: scrollable_positioned_list: ^0.3.8
     scrollex: ^1.0.3
   ```

2. Replace the import with either of these. Both export the same classes.

   ```dart
   // was: import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
   import 'package:scrollex/scrollable_positioned_list.dart';
   // or
   import 'package:scrollex/scrollex.dart';
   ```

The classes, constructor parameters and defaults are those of 0.3.8, so the rest of your code compiles unchanged. The list behaves as before, except for the fixes and the one change listed below.

Files under `src/` are internal and can change in any release. If you imported `package:scrollable_positioned_list/src/...`, use the public classes instead.

### Changed in 1.0.0

`ScrollOffsetListener.changes` is now a broadcast stream:

- Several listeners can subscribe, and you can subscribe again after cancelling. In 0.3.8 a second `listen` threw `Bad state: Stream has already been listened to`.
- Deltas emitted while nobody listens are dropped. 0.3.8 kept them and delivered them to the first listener.

If you add up the deltas to track the scroll offset, subscribe before the list first scrolls, for example in the `initState` of the widget that creates the listener.

### Fixed in 1.0.0

The links lead to the issues reported against scrollable_positioned_list.

- **Index out of range.** `jumpTo`, `scrollTo` and `initialScrollIndex` now clamp the index: a negative index goes to the first item, an index past the end to the last item, and any index on an empty list to 0. They no longer crash or call `itemBuilder` with a negative index ([#287](https://github.com/google/flutter.widgets/issues/287), [#504](https://github.com/google/flutter.widgets/issues/504), [#112](https://github.com/google/flutter.widgets/issues/112), [#121](https://github.com/google/flutter.widgets/issues/121)).
- **No `PageStorage` above the list.** The list works without one, for example in an `Overlay` without a route. If another widget stored a value under the same key, the list ignores it and starts at `initialScrollIndex` instead of throwing a type error ([#110](https://github.com/google/flutter.widgets/issues/110), [#514](https://github.com/google/flutter.widgets/issues/514)).
- **List of zero size.** A list with zero height (or zero width, if horizontal) no longer computes NaN or infinite item positions, one possible source of the `Infinity or NaN toInt` error in the linked reports. While it has no size, `itemPositions` is empty and `scrollTo` jumps to the item without animation. The item appears once the list has a size. A list can have zero size while it is collapsed or squeezed by the keyboard ([#274](https://github.com/google/flutter.widgets/issues/274), [#493](https://github.com/google/flutter.widgets/issues/493)).
- **Order of positions.** `itemPositions` now lists the items sorted by `index`, so you no longer need to sort them. In 0.3.8 the order could change after a jump followed by a scroll back ([#412](https://github.com/google/flutter.widgets/issues/412), [#551](https://github.com/google/flutter.widgets/issues/551), [#429](https://github.com/google/flutter.widgets/issues/429), [#541](https://github.com/google/flutter.widgets/issues/541)).
- **SDK constraints.** 0.3.8 allowed Flutter versions below 3.7 but did not compile on them. `scrollex` requires Dart 3.6 and Flutter 3.27 and is tested on Flutter 3.27 ([#468](https://github.com/google/flutter.widgets/issues/468), [#479](https://github.com/google/flutter.widgets/issues/479), [#485](https://github.com/google/flutter.widgets/issues/485), [#498](https://github.com/google/flutter.widgets/issues/498), [#413](https://github.com/google/flutter.widgets/issues/413)).

### Fixed in 1.0.1

- **Leaks.** The list disposes the scroll controllers and notifiers it creates when it is removed, so widget tests with leak tracking turned on no longer report them. An `ItemPositionsListener` that you create still has no `dispose` method: see [Known issues](#known-issues).
- **Shared `PageStorageKey`.** A `ListView` or another scroll view under the same `PageStorageKey` as the list no longer throws a type error when it restores its offset. Before, the list saved its position in the slot where the `ListView` keeps its scroll offset. Now the list saves it separately, so each widget restores its own position. As before, the list saves nothing when there is no `PageStorageKey` on it or above it.

### Fixed in 1.0.2

The links lead to the issues reported against scrollable_positioned_list.

- **`scrollTo` futures.** The future of `scrollTo` always completes, without an error, also when a touch, `jumpTo` or another `scrollTo` interrupts the scroll, or when the list is removed. Before, it could wait forever, so code after `await scrollTo(...)` never ran, for example after two `scrollTo` calls in one frame ([#171](https://github.com/google/flutter.widgets/issues/171), [#408](https://github.com/google/flutter.widgets/issues/408)).
- **The latest call wins.** When `scrollTo` calls overlap, the latest one decides where the list stops. Before, the list could stop at an earlier target. A list removed in the frame after a `scrollTo` that interrupted another one no longer throws ([#70](https://github.com/google/flutter.widgets/issues/70)).
- **One controller, two lists.** A controller passed to a new list while the old list is still mounted drives the new list, and drives the old one again when the new one leaves. This covers an `Overlay`, an `AnimatedSwitcher`, a `Navigator` push and pop, a keyed swap, and lists inside the items of another list. Before, debug builds failed the `'_scrollableListState == null'` assertion and release builds detached the controller without a warning ([#288](https://github.com/google/flutter.widgets/issues/288)). A `ScrollOffsetController` passed to the list on a rebuild is now attached to it.
- **Controller without a list.** `jumpTo` and `scrollTo` called while `isAttached` is false throw a `StateError` that names `isAttached`, instead of a null check error or an assertion. `ScrollOffsetController.animateScroll` without a list returns a future that completes with a `StateError`. To start at an item, set `initialScrollIndex`. To move later, call `jumpTo` after the first frame, for example from a post-frame callback, not from `initState` ([#291](https://github.com/google/flutter.widgets/issues/291), [#408](https://github.com/google/flutter.widgets/issues/408)).

### Fixed in 1.0.3

- **Offset listener after a far `scrollTo`.** `ScrollOffsetListener` keeps reporting after a `scrollTo` to an item far from the visible ones. Before, it stopped reporting, even when the user scrolled the list. After another such `scrollTo` it reported wrong deltas. On iOS and macOS, a far `scrollTo` to an item near the start or end can spring back. The deltas of that movement are now reported too, with either value of `recordProgrammaticScrolls`.
- **`recordProgrammaticScrolls: false`.** This setting skips only the cross-fade of a `scrollTo` to a far item, by default one more than about two screens away. The deltas of `animateScroll`, `jumpTo` and a `scrollTo` to a nearer item are reported. After a far `scrollTo` the bug hid them; now you receive them. Check code that treats every delta as a scroll by the user: a delta does not say whether the user or your code moved the list.

## Usage

`ScrollablePositionedList.builder` works like `ListView.builder`. Give it an `ItemScrollController` to move to an item and an `ItemPositionsListener` to see which items are on screen.

```dart
import 'package:flutter/material.dart';
import 'package:scrollex/scrollex.dart';

class ItemList extends StatefulWidget {
  const ItemList({super.key});

  @override
  State<ItemList> createState() => _ItemListState();
}

class _ItemListState extends State<ItemList> {
  final itemScrollController = ItemScrollController();
  final itemPositionsListener = ItemPositionsListener.create();

  @override
  Widget build(BuildContext context) {
    return ScrollablePositionedList.builder(
      itemCount: 500,
      itemBuilder: (context, index) => Text('Item $index'),
      itemScrollController: itemScrollController,
      itemPositionsListener: itemPositionsListener,
    );
  }
}
```

`ScrollablePositionedList.separated` takes an extra `separatorBuilder`, like `ListView.separated`. A complete app is in [example/lib/main.dart](example/lib/main.dart).

### Jump or scroll to an item

```dart
itemScrollController.jumpTo(index: 150);

await itemScrollController.scrollTo(
  index: 150,
  duration: const Duration(seconds: 1),
  curve: Curves.easeInOutCubic,
);
```

`alignment` (default 0) sets where the item's leading edge ends up, as a fraction of the list's height: 0 at the top, 0.5 in the middle, 1 at the bottom (the other way round with `reverse: true`). In a horizontal list it is a fraction of the width, from left to right. `initialScrollIndex` and `initialAlignment` do the same for the first build.

Call `jumpTo` and `scrollTo` only after the list is built; before that they throw a `StateError`. Check `itemScrollController.isAttached` if you are not sure. If two lists use the same controller, it moves the one that took it most recently.

### See which items are visible

```dart
itemPositionsListener.itemPositions.addListener(() {
  final positions = itemPositionsListener.itemPositions.value;
  if (positions.isEmpty) return;
  debugPrint('First visible item: ${positions.first.index}');
});
```

`itemPositions` lists the items that are at least partly visible, sorted by index and updated after each frame. Each `ItemPosition` has an `index`, an `itemLeadingEdge` and an `itemTrailingEdge`. The edges are fractions of the list's height (or width in a horizontal list), measured from its leading edge: 0 is the top, 1 the bottom, or the other way round with `reverse: true`. An item cut off at an edge has a value below 0 or above 1.

### Scroll by pixels (experimental)

`ScrollOffsetController` scrolls by a number of pixels from the current position. `ScrollOffsetListener` reports changes of the scroll offset in pixels. Both are marked experimental, as in scrollable_positioned_list.

```dart
final scrollOffsetController = ScrollOffsetController();
final scrollOffsetListener = ScrollOffsetListener.create();

// Pass both to the list:
//   scrollOffsetController: scrollOffsetController,
//   scrollOffsetListener: scrollOffsetListener,

final subscription = scrollOffsetListener.changes.listen((delta) {
  debugPrint('Scrolled by $delta px');
});
// Cancel the subscription in dispose().

scrollOffsetController.animateScroll(
  offset: 100,
  duration: const Duration(milliseconds: 300),
);
```

## Known issues

These bugs come from scrollable_positioned_list 0.3.8 and are still in 1.0.3. Fixes are planned in upcoming patch releases, except where noted.

- **No `dispose` for your listeners.** `ItemPositionsListener` has no `dispose` method, so widget tests with leak tracking turned on report each one you create. `ScrollOffsetListener` has no `dispose` either. The list itself disposes everything it creates. A `dispose` method is new API, so it is planned for a minor release.
- **`jumpTo` then `scrollTo` in one frame.** If `scrollTo` follows `jumpTo` in the same frame and targets an item that was visible before the jump, the list can stop at the wrong item. Until this is fixed, put `await WidgetsBinding.instance.endOfFrame;` between the two calls.
- **Bounce.** The list can spring back near its end: after a repeated `jumpTo`, after adding items and jumping to them, on the first build of a short list with `initialScrollIndex`, and after `scrollTo` on iOS and macOS ([#276](https://github.com/google/flutter.widgets/issues/276), [#103](https://github.com/google/flutter.widgets/issues/103), [#151](https://github.com/google/flutter.widgets/issues/151), [#296](https://github.com/google/flutter.widgets/issues/296), [#167](https://github.com/google/flutter.widgets/issues/167), [#249](https://github.com/google/flutter.widgets/issues/249), [#234](https://github.com/google/flutter.widgets/issues/234), [#376](https://github.com/google/flutter.widgets/issues/376), [#386](https://github.com/google/flutter.widgets/issues/386)).
- **Right-to-left.** In a horizontal list with `TextDirection.rtl`, item positions, `scrollTo` and padding are wrong ([#192](https://github.com/google/flutter.widgets/issues/192), [#329](https://github.com/google/flutter.widgets/issues/329), [#527](https://github.com/google/flutter.widgets/issues/527)).
- **`shrinkWrap` without bounds.** With `shrinkWrap: true` inside a parent that does not limit its size, such as another scroll view, and `initialScrollIndex` above 0, items are painted off screen or not built ([#418](https://github.com/google/flutter.widgets/issues/418), [#545](https://github.com/google/flutter.widgets/issues/545), [#52](https://github.com/google/flutter.widgets/issues/52)).
- **`jumpTo` with items of different heights.** After a long manual scroll, `jumpTo` can land past the target. `scrollTo` lands correctly. A fix is being investigated ([#144](https://github.com/google/flutter.widgets/issues/144)).

### Limits of the current design

These follow from how the list is built. No fix is planned yet.

- **No `GlobalKey` in items.** A `scrollTo` to a far item cross-fades between two lists, so the visible items are built twice for a moment. An item with a `GlobalKey` then fails with a duplicate key error, and item state such as text in a `TextField` does not carry over ([#242](https://github.com/google/flutter.widgets/issues/242), [#137](https://github.com/google/flutter.widgets/issues/137)).
- **Items above the target grow upwards.** An item above the one you jumped or scrolled to (or above `initialScrollIndex`) that expands, such as an `ExpansionTile` or an `AnimatedContainer`, grows towards the top instead of pushing the items below it down ([#402](https://github.com/google/flutter.widgets/issues/402), [#522](https://github.com/google/flutter.widgets/issues/522)).

## Credits

`scrollex` continues [scrollable_positioned_list](https://github.com/google/flutter.widgets/tree/master/packages/scrollable_positioned_list), published under the BSD-3-Clause license, and keeps that license and its copyright notices. It includes work based on these upstream pull requests:

- kturney: no Material import in the list code ([#476](https://github.com/google/flutter.widgets/pull/476))
- mx1up: working without a `PageStorage` ([#484](https://github.com/google/flutter.widgets/pull/484))
- rignaneseleo: checking the type of the stored position ([#170](https://github.com/google/flutter.widgets/pull/170))
- gsurrel: the example app on the web ([#532](https://github.com/google/flutter.widgets/pull/532))
- altynbek132: one helper that builds both lists of the cross-fade ([#486](https://github.com/google/flutter.widgets/pull/486))
- ioprea: a controller taken by a new list before the old one leaves ([#317](https://github.com/google/flutter.widgets/pull/317))
- hwkim1127: the null check error from a controller after the list is rebuilt ([#512](https://github.com/google/flutter.widgets/pull/512))
- ankitkapoor2493: the offset listener after a `scrollTo` to a far item ([#496](https://github.com/google/flutter.widgets/pull/496))

Found a bug? [Open an issue](https://github.com/drivecode-team/scrollex/issues).

## Commercial support

`scrollex` is maintained by [DriveCode](https://drivecode.ai), a Flutter studio. For commercial support, custom features or app development, [get in touch](https://drivecode.ai/#contact).

## License

BSD-3-Clause. See [LICENSE](LICENSE).

---

Crafted with ❤️ by [DriveCode](https://drivecode.ai)
