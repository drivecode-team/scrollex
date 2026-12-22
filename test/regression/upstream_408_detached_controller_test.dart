// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#408 (also #291, #70): a controller used while no list
// had it failed with a null check error ("Null check operator used on a null
// value") or, in debug builds, a bare assertion. It throws a StateError that
// says what to do instead; ScrollOffsetController.animateScroll returns a
// future that completes with it.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

import '../helpers/pump_list.dart';

Matcher _stateErrorMentioning(List<String> parts) => isA<StateError>().having(
      (error) => error.message,
      'message',
      allOf([for (final part in parts) contains(part)]),
    );

/// The error [call] throws before it returns; a future it returns instead
/// fails the expectation.
Object? _thrownSynchronously(Object? Function() call) {
  try {
    final result = call();
    if (result is Future<void>) {
      result.ignore();
    }
    return null;
  } catch (error) {
    return error;
  }
}

class _JumpsInInitState extends StatefulWidget {
  const _JumpsInInitState({
    required this.controller,
    required this.onError,
    this.afterFirstFrame = false,
  });

  final ItemScrollController controller;
  final ValueChanged<Object> onError;
  final bool afterFirstFrame;

  @override
  State<_JumpsInInitState> createState() => _JumpsInInitStateState();
}

class _JumpsInInitStateState extends State<_JumpsInInitState> {
  @override
  void initState() {
    super.initState();
    void jump() {
      try {
        widget.controller.jumpTo(index: 10);
      } catch (error) {
        widget.onError(error);
      }
    }

    if (widget.afterFirstFrame) {
      WidgetsBinding.instance.addPostFrameCallback((_) => jump());
    } else {
      jump();
    }
  }

  @override
  Widget build(BuildContext context) =>
      list(itemScrollController: widget.controller);
}

void main() {
  group('ItemScrollController with no list', () {
    test('jumpTo throws a StateError', () {
      final controller = ItemScrollController();

      expect(
        _thrownSynchronously(() => controller.jumpTo(index: 3)),
        _stateErrorMentioning(['ItemScrollController', 'jumpTo', 'isAttached']),
      );
    });

    test('scrollTo throws a StateError instead of returning a future', () {
      final controller = ItemScrollController();

      expect(
        _thrownSynchronously(
          () => controller.scrollTo(index: 3, duration: scrollDuration),
        ),
        _stateErrorMentioning(
          ['ItemScrollController', 'scrollTo', 'isAttached'],
        ),
      );
    });

    test('scrollTo checks attachment before its other arguments', () {
      final controller = ItemScrollController();

      expect(
        _thrownSynchronously(
          () => controller.scrollTo(
            index: 3,
            duration: Duration.zero,
            opacityAnimationWeights: const [1],
          ),
        ),
        _stateErrorMentioning(['isAttached']),
      );
    });
  });

  group('ItemScrollController after its list is removed', () {
    Future<ItemScrollController> pumpThenRemove(WidgetTester tester) async {
      final controller = ItemScrollController();
      await pumpList(tester, list(itemScrollController: controller));
      await tester.pumpWidget(host(const SizedBox()));
      expect(controller.isAttached, isFalse);
      return controller;
    }

    testWidgets('jumpTo throws a StateError', (tester) async {
      final controller = await pumpThenRemove(tester);

      expect(
        _thrownSynchronously(() => controller.jumpTo(index: 3)),
        _stateErrorMentioning(['isAttached']),
      );
    }, variant: bothPhysics);

    testWidgets('scrollTo throws a StateError', (tester) async {
      final controller = await pumpThenRemove(tester);

      expect(
        _thrownSynchronously(
          () => controller.scrollTo(index: 3, duration: scrollDuration),
        ),
        _stateErrorMentioning(['isAttached']),
      );
    }, variant: bothPhysics);
  });

  group('ScrollOffsetController.animateScroll', () {
    test('with no list returns a future that completes with a StateError',
        () async {
      final controller = ScrollOffsetController();
      Future<void>? future;

      expect(
        _thrownSynchronously(
          () => future = controller.animateScroll(
            offset: 10,
            duration: scrollDuration,
          ),
        ),
        isNull,
      );
      await expectLater(
        future,
        throwsA(_stateErrorMentioning(['scrollOffsetController'])),
      );
    });

    testWidgets(
      'after the list is removed completes with a StateError',
      (tester) async {
        final controller = ScrollOffsetController();
        await pumpList(tester, list(scrollOffsetController: controller));
        await tester.pumpWidget(host(const SizedBox()));

        final outcome = Outcome(
          controller.animateScroll(offset: 10, duration: scrollDuration),
        );
        await tester.pump();

        expect(outcome.error, isA<StateError>());
      },
      variant: bothPhysics,
    );
  });

  group('jumpTo from the initState of a parent (#291)', () {
    testWidgets('throws a StateError before the list is built', (tester) async {
      final errors = <Object>[];
      final controller = ItemScrollController();

      await pumpList(
        tester,
        _JumpsInInitState(controller: controller, onError: errors.add),
      );

      expect(errors, [
        _stateErrorMentioning(['ItemScrollController', 'isAttached']),
      ]);
      expect(controller.isAttached, isTrue);
    }, variant: bothPhysics);

    testWidgets('works from a post-frame callback', (tester) async {
      final errors = <Object>[];
      final controller = ItemScrollController();

      await pumpList(
        tester,
        _JumpsInInitState(
          controller: controller,
          onError: errors.add,
          afterFirstFrame: true,
        ),
      );
      await tester.pump();

      expect(errors, isEmpty);
      expect(find.text('Item 10'), findsOneWidget);
      expect(find.text('Item 0'), findsNothing);
    }, variant: bothPhysics);
  });
}
