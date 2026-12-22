// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// The frame in which a scrollTo or animateScroll future completes is part of
// the behaviour apps see: code that awaits it runs in that frame. These
// numbers were recorded on scrollable_positioned_list 0.3.8 behaviour and must
// not move when the paths that used to hang are fixed.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

import '../helpers/pump_list.dart';

const _frame = Duration(milliseconds: 10);
const _maxFrames = 300;

void main() {
  /// Pumps [_frame]-long frames and describes when [outcome] became done:
  /// `'after frame N'` for a frame, `'before frame N'` for the action in
  /// [before] that runs just before frame N. Null if it is not done after
  /// [_maxFrames].
  Future<String?> completion(
    WidgetTester tester,
    Outcome outcome, {
    Map<int, Future<void> Function()> before = const {},
  }) async {
    for (var frame = 1; frame <= _maxFrames; frame++) {
      final action = before[frame];
      if (action != null) {
        await action();
        await tester.idle();
        if (outcome.isDone) return 'before frame $frame';
      }
      await tester.pump(_frame);
      if (outcome.isDone) return 'after frame $frame';
    }
    return null;
  }

  Future<void> touch(WidgetTester tester) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ScrollablePositionedList)),
    );
    await gesture.up();
  }

  group('ItemScrollController.scrollTo completes in a fixed frame', () {
    testWidgets('near scrollTo(5)', (tester) async {
      final controller = ItemScrollController();
      await pumpList(tester, list(itemScrollController: controller));

      final outcome = Outcome(
        controller.scrollTo(index: 5, duration: scrollDuration),
      );

      expect(await completion(tester, outcome), 'after frame 102');
      expect(outcome.completed, isTrue);
    }, variant: bothPhysics);

    testWidgets('far scrollTo(100)', (tester) async {
      final controller = ItemScrollController();
      await pumpList(tester, list(itemScrollController: controller));

      final outcome = Outcome(
        controller.scrollTo(index: 100, duration: scrollDuration),
      );

      expect(await completion(tester, outcome), 'after frame 103');
      expect(outcome.completed, isTrue);
    }, variant: bothPhysics);

    testWidgets('far scrollTo(100), horizontal and reversed', (tester) async {
      final controller = ItemScrollController();
      await pumpList(
        tester,
        const ListLayout(scrollDirection: Axis.horizontal, reverse: true)
            .build(itemScrollController: controller),
      );

      final outcome = Outcome(
        controller.scrollTo(index: 100, duration: scrollDuration),
      );

      expect(await completion(tester, outcome), 'after frame 103');
      expect(outcome.completed, isTrue);
    }, variant: bothPhysics);

    testWidgets('far scrollTo(100) interrupted by a touch mid cross-fade',
        (tester) async {
      final controller = ItemScrollController();
      await pumpList(tester, list(itemScrollController: controller));

      final outcome = Outcome(
        controller.scrollTo(index: 100, duration: scrollDuration),
      );

      expect(
        await completion(
          tester,
          outcome,
          before: {50: () => touch(tester)},
        ),
        'before frame 50',
      );
      expect(outcome.completed, isTrue);
    }, variant: bothPhysics);

    testWidgets(
        'far scrollTo(100) interrupted mid cross-fade by a far scrollTo(300): '
        'the first future', (tester) async {
      final controller = ItemScrollController();
      await pumpList(tester, list(itemScrollController: controller));

      final outcome = Outcome(
        controller.scrollTo(index: 100, duration: scrollDuration),
      );

      expect(
        await completion(
          tester,
          outcome,
          before: {
            50: () async => unawaited(
                  controller.scrollTo(index: 300, duration: scrollDuration),
                ),
          },
        ),
        'before frame 50',
      );
      expect(outcome.completed, isTrue);
      await pumpFor(tester);
    }, variant: bothPhysics);

    testWidgets('far scrollTo(100) whose list is removed mid cross-fade',
        (tester) async {
      final controller = ItemScrollController();
      await pumpList(tester, list(itemScrollController: controller));

      final outcome = Outcome(
        controller.scrollTo(index: 100, duration: scrollDuration),
      );

      expect(
        await completion(
          tester,
          outcome,
          before: {50: () => tester.pumpWidget(host(const SizedBox()))},
        ),
        'before frame 50',
      );
      expect(outcome.completed, isTrue);
    }, variant: bothPhysics);
  });

  group('ScrollOffsetController.animateScroll completes in a fixed frame', () {
    testWidgets('interrupted by a touch', (tester) async {
      final controller = ScrollOffsetController();
      await pumpList(tester, list(scrollOffsetController: controller));

      final outcome = Outcome(
        controller.animateScroll(offset: 400, duration: scrollDuration),
      );

      expect(
        await completion(
          tester,
          outcome,
          before: {30: () => touch(tester)},
        ),
        'before frame 30',
      );
      expect(outcome.completed, isTrue);
    }, variant: bothPhysics);
  });
}
