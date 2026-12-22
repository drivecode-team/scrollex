// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#171 (also #408 and #70; the #196 cases are guards):
// a far scrollTo that was interrupted before its cross-fade started (by
// another scrollTo or a jumpTo in the same frame, a touch, or the list being
// removed) returned a future that never completed, and a scrollTo deferred to
// the next frame started even when a later call had replaced it. Every
// scrollTo future completes normally, exactly once, and the latest call
// decides where the list ends.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

import '../helpers/pump_list.dart';

const _earlyCrossFade = Duration(milliseconds: 100);
const _midCrossFade = Duration(milliseconds: 500);

void main() {
  ItemPosition? positionOf(ItemPositionsListener listener, int index) {
    for (final position in listener.itemPositions.value) {
      if (position.index == index) return position;
    }
    return null;
  }

  void expectAtLeadingEdge(ItemPositionsListener listener, int index) {
    expect(
      positionOf(listener, index)?.itemLeadingEdge,
      moreOrLessEquals(0, epsilon: 1e-3),
      reason: 'visible: ${visibleIndexes(listener).toList()}',
    );
  }

  Future<ItemPositionsListener> pumpDefaultList(
    WidgetTester tester, {
    ItemScrollController? itemScrollController,
    ScrollOffsetController? scrollOffsetController,
  }) async {
    final positions = ItemPositionsListener.create();
    await pumpList(
      tester,
      list(
        itemScrollController: itemScrollController,
        scrollOffsetController: scrollOffsetController,
        itemPositionsListener: positions,
      ),
    );
    return positions;
  }

  Future<Outcome> startFarScroll(
    WidgetTester tester,
    ItemScrollController controller, {
    Duration until = _midCrossFade,
  }) async {
    final outcome = Outcome(
      controller.scrollTo(index: 100, duration: scrollDuration),
    );
    await tester.pump();
    await tester.pump(until);
    expect(builtLists(tester), 2, reason: 'cross-fade running');
    return outcome;
  }

  group('far scrollTo calls in one frame', () {
    for (final layout in ListLayout.all) {
      testWidgets(
        'three calls: every future completes and the list ends on 300 '
        '($layout)',
        (tester) async {
          final controller = ItemScrollController();
          final positions = ItemPositionsListener.create();
          await pumpList(
            tester,
            layout.build(
              itemScrollController: controller,
              itemPositionsListener: positions,
            ),
          );

          final outcomes = [
            for (final index in [100, 200, 300])
              Outcome(
                controller.scrollTo(index: index, duration: scrollDuration),
              ),
          ];
          await pumpFor(tester);

          expect(tester.takeException(), isNull);
          expect([for (final o in outcomes) o.completed], [true, true, true]);
          expectAtLeadingEdge(positions, 300);
        },
        variant: bothPhysics,
      );

      testWidgets(
        'three calls ending on the last item: every future completes '
        '($layout)',
        (tester) async {
          final controller = ItemScrollController();
          await pumpList(
              tester, layout.build(itemScrollController: controller));

          final outcomes = [
            for (final index in [100, 200, defaultItemCount - 1])
              Outcome(
                controller.scrollTo(index: index, duration: scrollDuration),
              ),
          ];
          await pumpFor(tester);

          expect(tester.takeException(), isNull);
          expect([for (final o in outcomes) o.completed], [true, true, true]);
        },
        variant: bothPhysics,
      );

      testWidgets(
        'pointer down before the next frame: the future completes and no '
        'cross-fade starts ($layout)',
        (tester) async {
          final controller = ItemScrollController();
          final positions = ItemPositionsListener.create();
          await pumpList(
            tester,
            layout.build(
              itemScrollController: controller,
              itemPositionsListener: positions,
            ),
          );

          final outcome = Outcome(
            controller.scrollTo(index: 300, duration: scrollDuration),
          );
          final gesture = await tester.startGesture(
            tester.getCenter(find.byType(ScrollablePositionedList)),
          );
          await gesture.up();
          await tester.pump();
          final listsAfterTouch = builtLists(tester);
          await pumpFor(tester);

          expect(tester.takeException(), isNull);
          expect(listsAfterTouch, 1);
          expect(outcome.completed, isTrue);
          expect(positionOf(positions, 300), isNull);
        },
        variant: bothPhysics,
      );
    }
  });

  group('scrollTo re-entrancy', () {
    testWidgets('two far calls in one frame: both futures complete',
        (tester) async {
      final controller = ItemScrollController();
      final positions =
          await pumpDefaultList(tester, itemScrollController: controller);

      final first = Outcome(
        controller.scrollTo(index: 100, duration: scrollDuration),
      );
      final second = Outcome(
        controller.scrollTo(index: 200, duration: scrollDuration),
      );
      await pumpFor(tester);

      expect(second.completed, isTrue, reason: 'second future');
      expect(first.completed, isTrue, reason: 'first future');
      expectAtLeadingEdge(positions, 200);
    }, variant: bothPhysics);

    testWidgets('far scrollTo then jumpTo in one frame: the future completes',
        (tester) async {
      final controller = ItemScrollController();
      final positions =
          await pumpDefaultList(tester, itemScrollController: controller);

      final outcome = Outcome(
        controller.scrollTo(index: 100, duration: scrollDuration),
      );
      controller.jumpTo(index: 50);
      await pumpFor(tester);

      expect(outcome.completed, isTrue);
      expectAtLeadingEdge(positions, 50);
    }, variant: bothPhysics);

    testWidgets('second far scrollTo during the cross-fade: both complete',
        (tester) async {
      final controller = ItemScrollController();
      final positions =
          await pumpDefaultList(tester, itemScrollController: controller);
      final first = await startFarScroll(tester, controller);

      final second = Outcome(
        controller.scrollTo(index: 300, duration: scrollDuration),
      );
      await pumpFor(tester);

      expect([first.completed, second.completed], [true, true]);
      expectAtLeadingEdge(positions, 300);
    }, variant: bothPhysics);

    testWidgets(
      'a far scrollTo awaited after another far scrollTo: both complete and '
      'the list ends on 200',
      (tester) async {
        final controller = ItemScrollController();
        final positions =
            await pumpDefaultList(tester, itemScrollController: controller);
        var firstDone = false;
        var secondDone = false;

        unawaited(() async {
          await controller.scrollTo(index: 100, duration: scrollDuration);
          firstDone = true;
          await controller.scrollTo(index: 200, duration: scrollDuration);
          secondDone = true;
        }());
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect([firstDone, secondDone], [true, true]);
        expectAtLeadingEdge(positions, 200);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'a far scrollTo chained with then() after another far scrollTo: both '
      'complete and the list ends on 200',
      (tester) async {
        final controller = ItemScrollController();
        final positions =
            await pumpDefaultList(tester, itemScrollController: controller);
        Outcome? second;

        final first = Outcome(
          controller.scrollTo(index: 100, duration: scrollDuration).then(
                (_) => second = Outcome(
                  controller.scrollTo(index: 200, duration: scrollDuration),
                ),
              ),
        );
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect(first.completed, isTrue);
        expect(second?.completed, isTrue);
        expectAtLeadingEdge(positions, 200);
      },
      variant: bothPhysics,
    );
  });

  group('list removed during scrollTo', () {
    testWidgets('mid cross-fade: no error, the future completes',
        (tester) async {
      final controller = ItemScrollController();
      await pumpDefaultList(tester, itemScrollController: controller);
      final outcome = await startFarScroll(tester, controller);

      await tester.pumpWidget(host(const SizedBox()));
      await pumpFor(tester);

      expect(tester.takeException(), isNull);
      expect(outcome.completed, isTrue);
    }, variant: bothPhysics);

    testWidgets('mid near scrollTo: no error, the future completes',
        (tester) async {
      final controller = ItemScrollController();
      await pumpDefaultList(tester, itemScrollController: controller);
      final outcome = Outcome(
        controller.scrollTo(index: 5, duration: scrollDuration),
      );
      await tester.pump();
      await tester.pump(_midCrossFade);

      await tester.pumpWidget(host(const SizedBox()));
      await pumpFor(tester);

      expect(tester.takeException(), isNull);
      expect(outcome.completed, isTrue);
    }, variant: bothPhysics);

    testWidgets(
      'in the frame after a scrollTo was deferred: no error, the deferred '
      'future completes (S5-11, #70)',
      (tester) async {
        final controller = ItemScrollController();
        await pumpDefaultList(tester, itemScrollController: controller);
        await startFarScroll(tester, controller);
        final deferred = Outcome(
          controller.scrollTo(index: 300, duration: scrollDuration),
        );

        await tester.pumpWidget(host(const SizedBox()));
        final error = tester.takeException();
        await pumpFor(tester);

        expect(error, isNull, reason: '$error');
        expect(deferred.completed, isTrue);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'before the cross-fade starts: the future completes (S5-10)',
      (tester) async {
        final controller = ItemScrollController();
        await pumpDefaultList(tester, itemScrollController: controller);
        final outcome = Outcome(
          controller.scrollTo(index: 100, duration: scrollDuration),
        );

        await tester.pumpWidget(host(const SizedBox()));
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect(outcome.completed, isTrue);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'while awaited: the future completes and the controller then throws a '
      'StateError (#408)',
      (tester) async {
        final controller = ItemScrollController();
        await pumpDefaultList(tester, itemScrollController: controller);
        var resumed = false;
        Object? errorAfterResume;
        unawaited(() async {
          await controller.scrollTo(index: 100, duration: scrollDuration);
          resumed = true;
          try {
            controller.jumpTo(index: 0);
          } catch (error) {
            errorAfterResume = error;
          }
        }());

        await tester.pumpWidget(host(const SizedBox()));
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect(resumed, isTrue);
        expect(errorAfterResume, isA<StateError>());
      },
      variant: bothPhysics,
    );
  });

  group('the latest call wins', () {
    testWidgets(
      'a deferred scrollTo replaced by a jumpTo in the same frame never moves '
      'the list',
      (tester) async {
        final controller = ItemScrollController();
        final positions =
            await pumpDefaultList(tester, itemScrollController: controller);
        final first = await startFarScroll(tester, controller);
        final seen = <int>{};
        positions.itemPositions.addListener(
          () => seen.addAll(visibleIndexes(positions)),
        );

        final deferred = Outcome(
          controller.scrollTo(index: 300, duration: scrollDuration),
        );
        controller.jumpTo(index: 50);
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect([first.completed, deferred.completed], [true, true]);
        expect(seen, isNot(contains(300)));
        expectAtLeadingEdge(positions, 50);
      },
      variant: bothPhysics,
    );

    for (final (name, until) in [
      ('mid', _midCrossFade),
      ('early', _earlyCrossFade),
    ]) {
      testWidgets(
        'jumpTo then a far scrollTo in the same frame, $name cross-fade: the '
        'new scroll runs and its future completes',
        (tester) async {
          final controller = ItemScrollController();
          final positions =
              await pumpDefaultList(tester, itemScrollController: controller);
          final first = await startFarScroll(tester, controller, until: until);

          controller.jumpTo(index: 50);
          final second = Outcome(
            controller.scrollTo(index: 300, duration: scrollDuration),
          );
          await pumpFor(tester);

          expect(tester.takeException(), isNull);
          expect([first.completed, second.completed], [true, true]);
          expectAtLeadingEdge(positions, 300);
        },
        variant: bothPhysics,
      );
    }

    testWidgets(
      'jumpTo from a post-frame callback of the frame that mounts the second '
      'list: no error, the jump wins',
      (tester) async {
        final controller = ItemScrollController();
        final positions =
            await pumpDefaultList(tester, itemScrollController: controller);

        final outcome = Outcome(
          controller.scrollTo(index: 100, duration: scrollDuration),
        );
        tester.binding.addPostFrameCallback(
          (_) => controller.jumpTo(index: 50),
        );
        await tester.pump();
        final errorInMountFrame = tester.takeException();
        await pumpFor(tester);

        expect(errorInMountFrame, isNull, reason: '$errorInMountFrame');
        expect(tester.takeException(), isNull);
        expect(outcome.completed, isTrue);
        expectAtLeadingEdge(positions, 50);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'jumpTo and a far scrollTo from a post-frame callback of the frame that '
      'mounts the second list: no error, the newest scroll wins',
      (tester) async {
        final controller = ItemScrollController();
        final positions =
            await pumpDefaultList(tester, itemScrollController: controller);
        Outcome? second;

        final first = Outcome(
          controller.scrollTo(index: 100, duration: scrollDuration),
        );
        tester.binding.addPostFrameCallback((_) {
          controller.jumpTo(index: 50);
          second = Outcome(
            controller.scrollTo(index: 300, duration: scrollDuration),
          );
        });
        await tester.pump();
        final errorInMountFrame = tester.takeException();
        await pumpFor(tester);

        expect(errorInMountFrame, isNull, reason: '$errorInMountFrame');
        expect(tester.takeException(), isNull);
        expect(first.completed, isTrue);
        expect(second?.completed, isTrue);
        expectAtLeadingEdge(positions, 300);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'pointer down while a scrollTo is deferred: the deferred scroll still '
      'starts, as in 0.3.8',
      (tester) async {
        final controller = ItemScrollController();
        final positions =
            await pumpDefaultList(tester, itemScrollController: controller);
        final first = await startFarScroll(tester, controller);

        final deferred = Outcome(
          controller.scrollTo(index: 300, duration: scrollDuration),
        );
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(ScrollablePositionedList)),
        );
        await gesture.up();
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect([first.completed, deferred.completed], [true, true]);
        expectAtLeadingEdge(positions, 300);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'itemCount shrinks during a far scrollTo: no error, the future '
      'completes on the last item',
      (tester) async {
        final controller = ItemScrollController();
        await pumpDefaultList(tester, itemScrollController: controller);
        final outcome = Outcome(
          controller.scrollTo(index: 400, duration: scrollDuration),
        );
        await tester.pump();
        await tester.pump(_midCrossFade);

        await tester.pumpWidget(
          host(list(itemScrollController: controller, itemCount: 50)),
        );
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect(outcome.completed, isTrue);
        expect(find.text('Item 49'), findsOneWidget);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'controller replaced mid cross-fade: the old future completes and the '
      'new controller drives the list',
      (tester) async {
        final first = ItemScrollController();
        final second = ItemScrollController();
        final positions =
            await pumpDefaultList(tester, itemScrollController: first);
        final outcome = await startFarScroll(tester, first);

        await tester.pumpWidget(
          host(
            list(
              itemScrollController: second,
              itemPositionsListener: positions,
            ),
          ),
        );
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect(outcome.completed, isTrue);
        expect(first.isAttached, isFalse);
        expect(second.isAttached, isTrue);
        second.jumpTo(index: 10);
        await tester.pump();
        expectAtLeadingEdge(positions, 10);
      },
      variant: bothPhysics,
    );
  });

  group('scroll notifications when a jumpTo stops a cross-fade', () {
    testWidgets(
      'the jump of the primary list reaches ancestors although the list was '
      'built while transitioning',
      (tester) async {
        final controller = ItemScrollController();
        final updates = <ScrollUpdateNotification>[];
        await pumpList(
          tester,
          NotificationListener<ScrollUpdateNotification>(
            onNotification: (notification) {
              updates.add(notification);
              return false;
            },
            child: list(itemScrollController: controller),
          ),
        );
        await startFarScroll(tester, controller, until: _earlyCrossFade);
        // The first tick only starts the animations; this one moves the
        // primary list while it is still the more visible one.
        await tester.pump(_earlyCrossFade);
        updates.clear();

        controller.jumpTo(index: 50);

        expect(updates, isNotEmpty);
        await pumpFor(tester);
        expect(tester.takeException(), isNull);
      },
      variant: bothPhysics,
    );
  });

  // The cross-fade starts with a jump of the second list, whose scroll
  // notifications reach ancestors synchronously. A listener that reacts with a
  // new call stops the far scroll from inside the code that starts it.
  group(
      'a call from an ancestor notification listener as the cross-fade starts',
      () {
    Future<void> reactOnce<T extends ScrollNotification>(
      WidgetTester tester, {
      required void Function(ItemScrollController controller) react,
      required List<Outcome> outcomes,
      required ItemPositionsListener positions,
      int nth = 1,
    }) async {
      final controller = ItemScrollController();
      var armed = false;
      var seen = 0;
      var reacted = false;
      await pumpList(
        tester,
        NotificationListener<T>(
          onNotification: (notification) {
            if (armed && !reacted && ++seen == nth) {
              reacted = true;
              react(controller);
            }
            return false;
          },
          child: list(
            itemScrollController: controller,
            itemPositionsListener: positions,
          ),
        ),
      );
      armed = true;
      outcomes.add(
        Outcome(controller.scrollTo(index: 300, duration: scrollDuration)),
      );
      await pumpFor(tester);
      expect(reacted, isTrue, reason: 'the listener saw a notification');
    }

    testWidgets(
      'jumpTo on the first ScrollEndNotification: no error, every future '
      'completes and the jump wins',
      (tester) async {
        final positions = ItemPositionsListener.create();
        final outcomes = <Outcome>[];
        await reactOnce<ScrollEndNotification>(
          tester,
          react: (controller) => controller.jumpTo(index: 50),
          outcomes: outcomes,
          positions: positions,
        );

        expect(tester.takeException(), isNull);
        expect([for (final outcome in outcomes) outcome.completed], [true]);
        expectAtLeadingEdge(positions, 50);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'scrollTo on the first ScrollEndNotification: no error, every future '
      'completes and the newer scroll wins',
      (tester) async {
        final positions = ItemPositionsListener.create();
        final outcomes = <Outcome>[];
        await reactOnce<ScrollEndNotification>(
          tester,
          react: (controller) => outcomes.add(
            Outcome(controller.scrollTo(index: 40, duration: scrollDuration)),
          ),
          outcomes: outcomes,
          positions: positions,
        );

        expect(tester.takeException(), isNull);
        expect(
          [for (final outcome in outcomes) outcome.completed],
          [true, true],
        );
        expectAtLeadingEdge(positions, 40);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'jumpTo on the first ScrollStartNotification: no error, every future '
      'completes and the jump wins',
      (tester) async {
        final positions = ItemPositionsListener.create();
        final outcomes = <Outcome>[];
        await reactOnce<ScrollStartNotification>(
          tester,
          react: (controller) => controller.jumpTo(index: 50),
          outcomes: outcomes,
          positions: positions,
        );

        expect(tester.takeException(), isNull);
        expect([for (final outcome in outcomes) outcome.completed], [true]);
        expectAtLeadingEdge(positions, 50);
      },
      variant: bothPhysics,
    );

    // The second start comes from the primary list's animateTo, after the
    // cross-fade has begun but before its future is wired to the animations.
    testWidgets(
      'jumpTo on the second ScrollStartNotification: no error, the future '
      'completes and the jump wins',
      (tester) async {
        final positions = ItemPositionsListener.create();
        final outcomes = <Outcome>[];
        await reactOnce<ScrollStartNotification>(
          tester,
          react: (controller) => controller.jumpTo(index: 50),
          outcomes: outcomes,
          positions: positions,
          nth: 2,
        );

        expect(tester.takeException(), isNull);
        expect([for (final outcome in outcomes) outcome.completed], [true]);
        expectAtLeadingEdge(positions, 50);
      },
      variant: bothPhysics,
    );
  });

  group('app lifecycle, resize and offset scrolls during scrollTo (#196)', () {
    testWidgets(
      'paused, resized and resumed mid scroll: no error, lands on 300',
      (tester) async {
        final controller = ItemScrollController();
        final positions =
            await pumpDefaultList(tester, itemScrollController: controller);
        final outcome = Outcome(
          controller.scrollTo(index: 300, duration: scrollDuration),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        tester.view.physicalSize = const Size(800, 400);
        await tester.pump();
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect(outcome.completed, isTrue);
        expectAtLeadingEdge(positions, 300);
      },
      variant: bothPhysics,
    );

    testWidgets('resized mid scroll: lands on 300', (tester) async {
      final controller = ItemScrollController();
      final positions =
          await pumpDefaultList(tester, itemScrollController: controller);
      final outcome = Outcome(
        controller.scrollTo(index: 300, duration: scrollDuration),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      tester.view.physicalSize = const Size(400, 200);
      await pumpFor(tester);

      expect(tester.takeException(), isNull);
      expect(outcome.completed, isTrue);
      expectAtLeadingEdge(positions, 300);
    }, variant: bothPhysics);

    testWidgets(
      'ScrollOffsetController.animateScroll during a far scrollTo: both '
      'futures complete',
      (tester) async {
        final itemController = ItemScrollController();
        final offsetController = ScrollOffsetController();
        await pumpDefaultList(
          tester,
          itemScrollController: itemController,
          scrollOffsetController: offsetController,
        );
        final scroll = Outcome(
          itemController.scrollTo(index: 300, duration: scrollDuration),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final offsetScroll = Outcome(
          offsetController.animateScroll(
            offset: 100,
            duration: scrollDuration,
          ),
        );
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect(scroll.completed, isTrue, reason: 'scrollTo future');
        expect(offsetScroll.completed, isTrue, reason: 'animateScroll future');
      },
      variant: bothPhysics,
    );

    testWidgets(
      'ScrollOffsetController.animateScroll started mid cross-fade moves the '
      'list that fades out: the future completes and the list ends on the '
      'scrollTo target, as in 0.3.8',
      (tester) async {
        final itemController = ItemScrollController();
        final offsetController = ScrollOffsetController();
        final positions = await pumpDefaultList(
          tester,
          itemScrollController: itemController,
          scrollOffsetController: offsetController,
        );
        final scroll = await startFarScroll(tester, itemController);

        final offsetScroll = Outcome(
          offsetController.animateScroll(
            offset: 5 * itemExtent,
            duration: scrollDuration,
          ),
        );
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect([scroll.completed, offsetScroll.completed], [true, true]);
        expectAtLeadingEdge(positions, 100);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'list removed while animateScroll runs: no error, the future completes',
      (tester) async {
        final offsetController = ScrollOffsetController();
        await pumpDefaultList(tester, scrollOffsetController: offsetController);
        final outcome = Outcome(
          offsetController.animateScroll(offset: 400, duration: scrollDuration),
        );
        await tester.pump(const Duration(milliseconds: 300));

        await tester.pumpWidget(host(const SizedBox()));
        await pumpFor(tester);

        expect(tester.takeException(), isNull);
        expect(outcome.completed, isTrue);
      },
      variant: bothPhysics,
    );
  });
}
