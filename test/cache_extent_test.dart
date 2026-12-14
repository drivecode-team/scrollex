// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// The cache extent decides which items exist outside the visible area:
// max(2 × viewport main axis, minCacheExtent) before and after it. These
// tests pin the built index ranges, so a change to how the viewport copies
// receive or keep the cache extent shows up as a different range.
//
// The semantics side of the cache is covered by the upstream test
// "Semantic tree contains items in cache" in
// scrollable_positioned_list_test.dart.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;
const _itemCount = 500;

/// An inclusive range of item indexes, compared as a set.
Set<int> _range(int first, int last) => {for (var i = first; i <= last; i++) i};

/// The indexes of the items that are built, including the offstage ones in
/// the cache area.
Set<int> _builtIndexes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text, skipOffstage: false))
    .map((text) => int.parse(text.data!.substring('Item '.length)))
    .toSet();

class _Config {
  const _Config(this.scrollDirection,
      {this.reverse = false, this.shrinkWrap = false});

  final Axis scrollDirection;
  final bool reverse;
  final bool shrinkWrap;

  @override
  String toString() => '${scrollDirection.name}'
      '${reverse ? ', reverse' : ''}'
      '${shrinkWrap ? ', shrinkWrap' : ''}';
}

final _allConfigs = [
  for (final scrollDirection in Axis.values)
    for (final reverse in [false, true])
      for (final shrinkWrap in [false, true])
        _Config(scrollDirection, reverse: reverse, shrinkWrap: shrinkWrap),
];

void main() {
  void setView(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  Widget buildList(
    _Config config, {
    ItemScrollController? itemScrollController,
    double? minCacheExtent,
  }) =>
      Directionality(
        textDirection: TextDirection.ltr,
        child: PageStorage(
          bucket: PageStorageBucket(),
          child: ScrollablePositionedList.builder(
            itemCount: _itemCount,
            itemScrollController: itemScrollController,
            scrollDirection: config.scrollDirection,
            reverse: config.reverse,
            shrinkWrap: config.shrinkWrap,
            minCacheExtent: minCacheExtent,
            itemBuilder: (context, index) => SizedBox(
              height:
                  config.scrollDirection == Axis.vertical ? _itemExtent : null,
              width: config.scrollDirection == Axis.horizontal
                  ? _itemExtent
                  : null,
              child: Text('Item $index'),
            ),
          ),
        ),
      );

  group('built items', () {
    for (final config in _allConfigs) {
      // 400 px viewport, 800 px cache on each side, 40 px items.
      testWidgets('default cache extent ($config)', (tester) async {
        setView(tester, _screenSize);
        final controller = ItemScrollController();
        await tester.pumpWidget(
          buildList(config, itemScrollController: controller),
        );

        // 10 visible + 20 after.
        expect(_builtIndexes(tester), _range(0, 29));

        controller.jumpTo(index: 250);
        await tester.pump();

        // 20 before + 10 visible + 20 after.
        expect(_builtIndexes(tester), _range(230, 279));
      });
    }
  });

  group('minCacheExtent', () {
    for (final config in _allConfigs) {
      // 2000 px cache on each side = 50 items.
      testWidgets('2000 builds more items than the default ($config)',
          (tester) async {
        setView(tester, _screenSize);
        final controller = ItemScrollController();
        await tester.pumpWidget(
          buildList(
            config,
            itemScrollController: controller,
            minCacheExtent: 2000,
          ),
        );

        expect(_builtIndexes(tester), _range(0, 59));

        controller.jumpTo(index: 250);
        await tester.pump();

        expect(_builtIndexes(tester), _range(200, 309));
      });
    }

    for (final config in const [
      _Config(Axis.vertical),
      _Config(Axis.vertical, shrinkWrap: true),
      _Config(Axis.horizontal),
      _Config(Axis.horizontal, shrinkWrap: true),
    ]) {
      testWidgets(
          'a change on the same list applies on the next frame ($config)',
          (tester) async {
        setView(tester, _screenSize);
        final controller = ItemScrollController();
        await tester.pumpWidget(
          buildList(config,
              itemScrollController: controller, minCacheExtent: 0),
        );
        final state = tester.state(find.byType(ScrollablePositionedList));
        expect(_builtIndexes(tester), _range(0, 29));

        await tester.pumpWidget(
          buildList(
            config,
            itemScrollController: controller,
            minCacheExtent: 2000,
          ),
        );

        // The same element and render objects were updated, not replaced.
        expect(
            tester.state(find.byType(ScrollablePositionedList)), same(state));
        expect(_builtIndexes(tester), _range(0, 59));

        controller.jumpTo(index: 250);
        await tester.pump();
        expect(_builtIndexes(tester), _range(200, 309));

        await tester.pumpWidget(
          buildList(config,
              itemScrollController: controller, minCacheExtent: 0),
        );

        expect(_builtIndexes(tester), _range(230, 279));
      });
    }
  });

  group('view size', () {
    for (final config in const [
      _Config(Axis.vertical),
      _Config(Axis.vertical, shrinkWrap: true),
      _Config(Axis.horizontal),
      _Config(Axis.horizontal, shrinkWrap: true),
    ]) {
      testWidgets('growing the view from 400 to 800 grows the range ($config)',
          (tester) async {
        setView(tester, _screenSize);
        final controller = ItemScrollController();
        await tester.pumpWidget(
          buildList(config, itemScrollController: controller),
        );
        expect(_builtIndexes(tester), _range(0, 29));

        tester.view.physicalSize = _screenSize * 2;
        await tester.pump();

        // 800 px viewport, 1600 px cache: 20 visible + 40 after.
        expect(_builtIndexes(tester), _range(0, 59));

        controller.jumpTo(index: 250);
        await tester.pump();

        // 40 before + 20 visible + 40 after.
        expect(_builtIndexes(tester), _range(210, 309));
      });
    }
  });
}
