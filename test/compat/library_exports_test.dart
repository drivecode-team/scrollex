// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollable_positioned_list.dart' as spl;
import 'package:scrollex/scrollex.dart' as scrollex;

void main() {
  test('both libraries export the same types', () {
    // An app may import one library in some files and the other elsewhere;
    // the values must stay assignable across them.
    expect(scrollex.ScrollablePositionedList, spl.ScrollablePositionedList);
    expect(scrollex.ItemScrollController, spl.ItemScrollController);
    expect(scrollex.ScrollOffsetController, spl.ScrollOffsetController);
    expect(scrollex.ItemPositionsListener, spl.ItemPositionsListener);
    expect(scrollex.ItemPosition, spl.ItemPosition);
    expect(scrollex.ScrollOffsetListener, spl.ScrollOffsetListener);

    final spl.ItemScrollController controller = scrollex.ItemScrollController();
    final spl.ItemPositionsListener listener =
        scrollex.ItemPositionsListener.create();
    expect(controller, isA<scrollex.ItemScrollController>());
    expect(listener, isA<scrollex.ItemPositionsListener>());
  });
}
