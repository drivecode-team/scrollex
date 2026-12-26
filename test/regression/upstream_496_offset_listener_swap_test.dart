// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#496: a far scrollTo ends with the secondary list as
// the new primary one, but the offset listener stayed on the scroll controller
// of the old primary. The user's own scrolls were no longer reported, and the
// next far scrollTo added a delta between two unrelated offsets. A list that
// reached an item with a far scrollTo reports the same deltas as a list that
// started there.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

import '../helpers/pump_list.dart';

const _frame = Duration(milliseconds: 100);
const _framesPerScroll = 10;
const _farIndex = 100;

// The cross-fade shows the secondary list at half opacity after 500 ms. A
// scroll stopped before that keeps the primary list, one stopped later swaps.
const _framesBeforeSwap = 2;
const _framesAfterSwap = 8;

// macOS bounces with a different spring than iOS.
const _springBackPlatforms = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.macOS,
  TargetPlatform.android,
});

class _Recorder {
  _Recorder({bool recordProgrammaticScrolls = true})
      : listener = ScrollOffsetListener.create(
          recordProgrammaticScrolls: recordProgrammaticScrolls,
        ) {
    subscribe(deltas);
  }

  final ScrollOffsetListener listener;
  final deltas = <double>[];

  // Awaiting a cancel inside testWidgets can hang, so the subscription is
  // cancelled in a tear-down without awaiting it.
  void subscribe(List<double> target) {
    final subscription = listener.changes.listen(target.add);
    addTearDown(() => unawaited(subscription.cancel()));
  }

  double get sum => _sum(deltas);

  List<double> take() {
    final taken = [...deltas];
    deltas.clear();
    return taken;
  }
}

double _sum(List<double> deltas) => deltas.fold<double>(0, (a, b) => a + b);

Matcher _closeToAll(List<double> expected) => pairwiseCompare<double, double>(
      expected,
      (expected, actual) => (expected - actual).abs() < 0.01,
      'within 0.01 of',
    );

// One delta per frame: a zero or doubled delta means that the secondary list
// is reported as well.
Matcher _evenDeltas(double total) =>
    _closeToAll(List.filled(_framesPerScroll, total / _framesPerScroll));

Finder get _list => find.byType(ScrollablePositionedList);

// Fails the build of the lists, so that an ErrorWidget replaces their
// scrollables.
class _FailingPadding extends EdgeInsets {
  const _FailingPadding() : super.all(0);

  @override
  EdgeInsets copyWith({
    double? left,
    double? top,
    double? right,
    double? bottom,
  }) =>
      throw StateError('padding');
}

void main() {
  Future<void> settle(WidgetTester tester) => pumpFor(tester, frame: _frame);

  Future<void> pumpFrames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(_frame);
    }
  }

  Future<void> farScroll(
    WidgetTester tester,
    ItemScrollController controller, {
    int index = _farIndex,
  }) async {
    unawaited(controller.scrollTo(index: index, duration: scrollDuration));
    await tester.pump();
    // A scrollTo that replaces a running one starts a frame later.
    await tester.pump();
    expect(builtLists(tester), 2, reason: 'scrollTo($index) cross-fades');
    await settle(tester);
    expect(builtLists(tester), 1, reason: 'scrollTo($index) ended');
  }

  // Leaves a far scroll in the middle of its cross-fade.
  Future<void> startFarScroll(
    WidgetTester tester,
    ItemScrollController controller, {
    required int frames,
  }) async {
    unawaited(controller.scrollTo(index: _farIndex, duration: scrollDuration));
    await tester.pump();
    await tester.pump();
    await pumpFrames(tester, frames);
    expect(builtLists(tester), 2, reason: 'cross-fade running');
  }

  Future<void> dragBy(
    WidgetTester tester,
    double pixels, {
    ListLayout layout = ListLayout.standard,
  }) async {
    final distance = layout.reverse ? pixels : -pixels;
    await tester.drag(
      _list,
      layout.scrollDirection == Axis.vertical
          ? Offset(0, distance)
          : Offset(distance, 0),
    );
    await settle(tester);
  }

  // The distance between the start of the content and of the viewport, from
  // the reported item positions, which are rounded to whole pixels.
  double contentOffset(
    ItemPositionsListener listener, {
    ListLayout layout = ListLayout.standard,
  }) {
    final position = listener.itemPositions.value.first;
    final extent = layout.separated ? itemExtent + 10 : itemExtent;
    return position.index * extent -
        position.itemLeadingEdge * screenSize.height;
  }

  // Drags the list and expects [recorder] to report exactly that movement.
  Future<void> expectDragReported(
    WidgetTester tester,
    _Recorder recorder,
    ItemPositionsListener positions, {
    ListLayout layout = ListLayout.standard,
    String? reason,
  }) async {
    recorder.take();
    final before = contentOffset(positions, layout: layout);
    await dragBy(tester, 100, layout: layout);
    final moved = contentOffset(positions, layout: layout) - before;
    // A test drag moves the list by less on iOS, as it does a ListView.
    expect(moved, greaterThan(50), reason: 'the drag moved the list');
    expect(
      recorder.sum,
      moreOrLessEquals(moved, epsilon: 1.5),
      reason: '${reason ?? 'drag'}, deltas: ${recorder.deltas}',
    );
  }

  for (final record in [true, false]) {
    group('recordProgrammaticScrolls: $record,', () {
      late ItemScrollController controller;
      late ScrollOffsetController offsetController;
      late ItemPositionsListener positions;
      late _Recorder recorder;

      Future<void> pumpRecordedList(
        WidgetTester tester, {
        ListLayout layout = ListLayout.standard,
      }) async {
        controller = ItemScrollController();
        offsetController = ScrollOffsetController();
        positions = ItemPositionsListener.create();
        recorder = _Recorder(recordProgrammaticScrolls: record);
        await pumpList(
          tester,
          layout.build(
            itemScrollController: controller,
            scrollOffsetController: offsetController,
            itemPositionsListener: positions,
            scrollOffsetListener: recorder.listener,
          ),
        );
      }

      group('a drag is reported', () {
        for (final layout in ListLayout.all) {
          testWidgets('after a far scrollTo ($layout)', (tester) async {
            await pumpRecordedList(tester, layout: layout);

            await farScroll(tester, controller);

            await expectDragReported(tester, recorder, positions,
                layout: layout);
          }, variant: bothPhysics);
        }

        testWidgets('after each of several far scrollTos', (tester) async {
          await pumpRecordedList(tester);

          for (final index in [100, 300, 50, 200]) {
            await farScroll(tester, controller, index: index);
            await expectDragReported(tester, recorder, positions,
                reason: 'drag after scrollTo($index)');
          }
        }, variant: bothPhysics);

        testWidgets('after far scrollTos without a drag in between',
            (tester) async {
          await pumpRecordedList(tester);

          await farScroll(tester, controller, index: 100);
          await farScroll(tester, controller, index: 300);

          await expectDragReported(tester, recorder, positions);
        }, variant: bothPhysics);

        testWidgets('after a far scrollTo and a jumpTo', (tester) async {
          await pumpRecordedList(tester);
          await farScroll(tester, controller);

          controller.jumpTo(index: 200);
          await settle(tester);

          await expectDragReported(tester, recorder, positions);
        }, variant: bothPhysics);

        testWidgets('after a near scrollTo', (tester) async {
          await pumpRecordedList(tester);

          unawaited(controller.scrollTo(index: 5, duration: scrollDuration));
          await tester.pump();
          expect(builtLists(tester), 1, reason: 'no cross-fade');
          await settle(tester);

          await expectDragReported(tester, recorder, positions);
        }, variant: bothPhysics);

        testWidgets('after a jumpTo', (tester) async {
          await pumpRecordedList(tester);

          controller.jumpTo(index: _farIndex);
          await settle(tester);

          await expectDragReported(tester, recorder, positions);
        }, variant: bothPhysics);

        for (final (moment, frames) in [
          ('before', _framesBeforeSwap),
          ('after', _framesAfterSwap),
        ]) {
          testWidgets(
              'after a touch that stops a cross-fade $moment its middle',
              (tester) async {
            await pumpRecordedList(tester);
            await startFarScroll(tester, controller, frames: frames);
            recorder.take();

            await tester.tap(_list);
            await settle(tester);

            expect(builtLists(tester), 1);
            expect(recorder.take(), isEmpty, reason: 'the list stands still');
            await expectDragReported(tester, recorder, positions);
          }, variant: bothPhysics);

          testWidgets(
              'after a jumpTo that stops a cross-fade $moment its middle',
              (tester) async {
            await pumpRecordedList(tester);
            await startFarScroll(tester, controller, frames: frames);

            controller.jumpTo(index: 200);
            await settle(tester);

            expect(leadingIndex(positions), 200);
            await expectDragReported(tester, recorder, positions);
          }, variant: bothPhysics);

          testWidgets(
              'after a far scrollTo that replaces another $moment its middle',
              (tester) async {
            await pumpRecordedList(tester);
            await startFarScroll(tester, controller, frames: frames);

            await farScroll(tester, controller, index: 300);

            expect(leadingIndex(positions), 300);
            await expectDragReported(tester, recorder, positions);
          }, variant: bothPhysics);
        }

        testWidgets('when it is the touch that stops a late cross-fade',
            (tester) async {
          await pumpRecordedList(tester);
          await startFarScroll(tester, controller, frames: _framesAfterSwap);
          final gesture = await tester.startGesture(tester.getCenter(_list));
          await tester.pump();
          await tester.pump();
          recorder.take();
          final before = contentOffset(positions);

          for (var i = 0; i < 5; i++) {
            await gesture.moveBy(const Offset(0, -20));
            await tester.pump(_frame);
          }
          await gesture.up();
          await settle(tester);

          final moved = contentOffset(positions) - before;
          expect(moved, greaterThan(50), reason: 'the drag moved the list');
          expect(recorder.sum, moreOrLessEquals(moved, epsilon: 1.5),
              reason: 'deltas: ${recorder.deltas}');
        }, variant: bothPhysics);
      });

      for (final swapped in [false, true]) {
        final state = swapped ? 'after' : 'without';

        testWidgets('a near scrollTo is reported $state a far scrollTo',
            (tester) async {
          await pumpRecordedList(tester);
          if (swapped) await farScroll(tester, controller);
          recorder.take();
          final first = swapped ? _farIndex : 0;

          unawaited(
            controller.scrollTo(index: first + 5, duration: scrollDuration),
          );
          await settle(tester);

          expect(recorder.deltas, _evenDeltas(5 * itemExtent));
        }, variant: bothPhysics);

        testWidgets('an animateScroll is reported $state a far scrollTo',
            (tester) async {
          await pumpRecordedList(tester);
          if (swapped) await farScroll(tester, controller);
          recorder.take();

          unawaited(
            offsetController.animateScroll(
                offset: 80, duration: scrollDuration),
          );
          await settle(tester);

          expect(recorder.deltas, _evenDeltas(80));
        }, variant: bothPhysics);

        testWidgets(
            'the reset of the scroll offset by a jumpTo is reported $state a '
            'far scrollTo', (tester) async {
          await pumpRecordedList(tester);
          if (swapped) await farScroll(tester, controller);
          recorder.take();
          await dragBy(tester, 100);
          final dragged = _sum(recorder.take());
          expect(dragged, greaterThan(50));

          controller.jumpTo(index: 200);
          await settle(tester);
          expect(recorder.take(), _closeToAll([-dragged]));

          controller.jumpTo(index: 210);
          await settle(tester);
          expect(recorder.deltas, isEmpty, reason: 'the offset was already 0');
        }, variant: bothPhysics);
      }

      for (final (edge, first, index, alignment, springBack) in [
        ('end', 0, defaultItemCount - 1, 0.0, -360.0),
        ('start', 300, 0, 0.5, 200.0),
      ]) {
        testWidgets(
            'the spring-back after a far scrollTo past the $edge of the '
            'list is reported', (tester) async {
          await pumpRecordedList(tester);
          controller.jumpTo(index: first);
          await tester.pump();

          unawaited(
            controller.scrollTo(
              index: index,
              alignment: alignment,
              duration: scrollDuration,
            ),
          );
          await tester.pump();
          await tester.pump();
          expect(builtLists(tester), 2, reason: 'cross-fade running');
          await pumpFrames(tester, _framesPerScroll);
          recorder.take();
          await settle(tester);
          expect(builtLists(tester), 1, reason: 'cross-fade ended');

          if (defaultTargetPlatform == TargetPlatform.android) {
            expect(recorder.deltas, isEmpty);
          } else {
            expect(recorder.sum, moreOrLessEquals(springBack, epsilon: 0.01));
          }
        }, variant: _springBackPlatforms);
      }

      testWidgets(
          'a drag is reported after a build error that ended a late cross-fade',
          (tester) async {
        Widget build({EdgeInsets? padding}) => ScrollablePositionedList.builder(
              itemCount: defaultItemCount,
              itemBuilder: (context, index) =>
                  SizedBox(height: itemExtent, child: Text('Item $index')),
              itemScrollController: controller,
              scrollOffsetListener: recorder.listener,
              padding: padding,
            );
        controller = ItemScrollController();
        recorder = _Recorder(recordProgrammaticScrolls: record);
        await pumpList(tester, build());
        final scroll = Outcome(
          controller.scrollTo(index: _farIndex, duration: scrollDuration),
        );
        await tester.pump();
        await tester.pump();
        await pumpFrames(tester, _framesAfterSwap);

        await tester.pumpWidget(host(build(padding: const _FailingPadding())));
        expect(tester.takeException(), isNotNull);
        await tester.pumpWidget(host(build()));
        await settle(tester);

        expect(scroll.error, isNull);
        expect(scroll.completed, isTrue);
        expect(builtLists(tester), 1);
        recorder.take();
        final item = find.text('Item ${_farIndex + 5}');
        final before = tester.getTopLeft(item).dy;
        await dragBy(tester, 100);
        final moved = before - tester.getTopLeft(item).dy;
        expect(moved, greaterThan(50), reason: 'the drag moved the list');
        expect(recorder.sum, moreOrLessEquals(moved, epsilon: 0.01));
      }, variant: bothPhysics);

      group('a list that got there with a far scrollTo reports', () {
        // The deltas of [action] on a list that shows [index], either from
        // the start or after a far scrollTo.
        Future<List<double>> deltasOf(
          WidgetTester tester,
          Future<void> Function() action, {
          required int index,
          required bool afterFarScroll,
        }) async {
          final controller = ItemScrollController();
          final recorder = _Recorder(recordProgrammaticScrolls: record);
          await pumpList(
            tester,
            list(
              key: UniqueKey(),
              itemScrollController: controller,
              scrollOffsetListener: recorder.listener,
              initialScrollIndex: afterFarScroll ? 300 : index,
            ),
          );
          if (afterFarScroll) await farScroll(tester, controller, index: index);
          recorder.take();
          await action();
          await settle(tester);
          return recorder.take();
        }

        Future<void> expectSameDeltas(
          WidgetTester tester,
          Future<void> Function() action, {
          int index = _farIndex,
        }) async {
          final expected = await deltasOf(tester, action,
              index: index, afterFarScroll: false);
          final actual = await deltasOf(tester, action,
              index: index, afterFarScroll: true);
          expect(expected, isNotEmpty);
          expect(actual, _closeToAll(expected));
        }

        testWidgets('the same deltas for a fling', (tester) async {
          await expectSameDeltas(
            tester,
            () => tester.fling(_list, const Offset(0, -100), 1000),
          );
        }, variant: bothPhysics);

        testWidgets('the same deltas for a mouse wheel', (tester) async {
          await expectSameDeltas(
            tester,
            () => tester.sendEventToBinding(
              PointerScrollEvent(
                position: tester.getCenter(_list),
                scrollDelta: const Offset(0, 70),
              ),
            ),
          );
        }, variant: bothPhysics);

        testWidgets('the same deltas at the start of the list', (tester) async {
          await expectSameDeltas(tester, index: 0, () async {
            // Overscrolls on iOS and stays put on Android.
            await dragBy(tester, -100);
            await dragBy(tester, 100);
          });
        }, variant: bothPhysics);
      });

      group('the listener', () {
        testWidgets(
            'reaches subscribers added before, during and after the swap',
            (tester) async {
          await pumpRecordedList(tester);
          final during = <double>[];
          final after = <double>[];
          await startFarScroll(tester, controller, frames: _framesBeforeSwap);
          recorder.subscribe(during);
          await settle(tester);
          recorder.subscribe(after);
          await tester.pump();
          expect(after, isEmpty, reason: 'nothing is replayed');
          during.clear();

          await expectDragReported(tester, recorder, positions);

          expect(during, recorder.deltas);
          expect(after, recorder.deltas);
        }, variant: bothPhysics);

        for (final moment in ['before', 'during', 'after']) {
          testWidgets('can be replaced $moment a far scrollTo', (tester) async {
            await pumpRecordedList(tester);
            final replacement = _Recorder(recordProgrammaticScrolls: record);
            Future<void> replace() async {
              await tester.pumpWidget(
                host(
                  list(
                    itemScrollController: controller,
                    itemPositionsListener: positions,
                    scrollOffsetListener: replacement.listener,
                  ),
                ),
              );
              recorder.take();
            }

            if (moment == 'before') await replace();
            await startFarScroll(tester, controller, frames: _framesBeforeSwap);
            if (moment == 'during') await replace();
            await settle(tester);
            if (moment == 'after') await replace();

            await expectDragReported(tester, replacement, positions);
            expect(recorder.deltas, isEmpty, reason: 'the old listener');
          }, variant: bothPhysics);
        }

        testWidgets('can be added to a list after a far scrollTo',
            (tester) async {
          controller = ItemScrollController();
          positions = ItemPositionsListener.create();
          recorder = _Recorder(recordProgrammaticScrolls: record);
          Widget build({ScrollOffsetListener? listener}) => list(
                itemScrollController: controller,
                itemPositionsListener: positions,
                scrollOffsetListener: listener,
              );
          await pumpList(tester, build());
          await farScroll(tester, controller);

          await tester.pumpWidget(host(build(listener: recorder.listener)));
          await tester.pump();

          expect(recorder.deltas, isEmpty, reason: 'no catch-up delta');
          await expectDragReported(tester, recorder, positions);
        }, variant: bothPhysics);

        for (final (moment, frames) in [
          ('during', _framesAfterSwap),
          ('after', _framesPerScroll + 2),
        ]) {
          testWidgets(
              'can be used by a new list when the old one is removed $moment a '
              'far scrollTo', (tester) async {
            await pumpRecordedList(tester);
            unawaited(
              controller.scrollTo(index: _farIndex, duration: scrollDuration),
            );
            await tester.pump();
            await tester.pump();
            await pumpFrames(tester, frames);
            await tester.pumpWidget(host(const SizedBox()));
            await settle(tester);
            recorder.take();

            await tester.pumpWidget(
              host(
                list(
                  itemScrollController: controller,
                  itemPositionsListener: positions,
                  scrollOffsetListener: recorder.listener,
                ),
              ),
            );
            await tester.pump();

            expect(recorder.deltas, isEmpty);
            await expectDragReported(tester, recorder, positions);
          }, variant: bothPhysics);
        }

        testWidgets('ignores a scrollable inside an item', (tester) async {
          controller = ItemScrollController();
          recorder = _Recorder(recordProgrammaticScrolls: record);
          setView(tester);
          final nested = find.byType(ListView);
          await tester.pumpWidget(
            host(
              ScrollablePositionedList.builder(
                itemCount: defaultItemCount,
                itemScrollController: controller,
                scrollOffsetListener: recorder.listener,
                itemBuilder: (context, index) => SizedBox(
                  height: itemExtent,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: 100,
                    itemBuilder: (context, column) =>
                        SizedBox(width: 50, child: Text('$index/$column')),
                  ),
                ),
              ),
            ),
          );

          await tester.drag(nested.hitTestable().first, const Offset(-200, 0));
          await settle(tester);
          expect(recorder.deltas, isEmpty);

          await farScroll(tester, controller);
          recorder.take();
          await tester.drag(nested.hitTestable().first, const Offset(-200, 0));
          await settle(tester);
          expect(recorder.deltas, isEmpty);
        }, variant: bothPhysics);
      });
    });
  }

  group('recordProgrammaticScrolls: true reports', () {
    late ItemScrollController controller;
    late _Recorder recorder;

    Future<void> pumpRecordedList(WidgetTester tester) async {
      controller = ItemScrollController();
      recorder = _Recorder();
      await pumpList(
        tester,
        list(
          itemScrollController: controller,
          scrollOffsetListener: recorder.listener,
        ),
      );
    }

    testWidgets('the primary list only during a cross-fade', (tester) async {
      await pumpRecordedList(tester);

      await farScroll(tester, controller);

      expect(recorder.deltas, _evenDeltas(2 * screenSize.height));
    }, variant: bothPhysics);

    testWidgets('two viewports for every far scrollTo in a row',
        (tester) async {
      await pumpRecordedList(tester);

      for (final (index, sign) in [(100, 1), (300, 1), (50, -1), (200, 1)]) {
        await farScroll(tester, controller, index: index);
        expect(recorder.take(), _evenDeltas(sign * 2 * screenSize.height),
            reason: 'scrollTo($index)');
      }
    }, variant: bothPhysics);

    testWidgets(
        'two viewports for a far scrollTo that replaces a late cross-fade',
        (tester) async {
      await pumpRecordedList(tester);
      await startFarScroll(tester, controller, frames: _framesAfterSwap);
      recorder.take();

      await farScroll(tester, controller, index: 300);

      expect(recorder.deltas, _evenDeltas(2 * screenSize.height));
    }, variant: bothPhysics);
  });

  testWidgets(
      'recordProgrammaticScrolls: false reports nothing for far scrollTos in '
      'a row', (tester) async {
    final controller = ItemScrollController();
    final recorder = _Recorder(recordProgrammaticScrolls: false);
    await pumpList(
      tester,
      list(
        itemScrollController: controller,
        scrollOffsetListener: recorder.listener,
      ),
    );

    for (final index in [100, 300, 50, 200]) {
      await farScroll(tester, controller, index: index);
      expect(recorder.deltas, isEmpty, reason: 'scrollTo($index)');
    }
  }, variant: bothPhysics);
}
