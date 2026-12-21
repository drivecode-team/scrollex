// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrollex_example/main.dart';

const _buttonKeys = <String>[
  'Scroll0',
  'Scroll5',
  'Scroll10',
  'Scroll100',
  'Scroll1000',
  'Scroll5000',
  'ScrollBy-1000',
  'ScrollBy-100',
  'ScrollBy-10',
  'ScrollBy10',
  'ScrollBy100',
  'ScrollBy1000',
  'Jump0',
  'Jump5',
  'Jump10',
  'Jump100',
  'Jump1000',
  'Jump5000',
];

void main() {
  const screens = <String, Size>{
    'a 402 x 874 phone in portrait': Size(402, 874),
    'a 402 x 874 phone in landscape': Size(874, 402),
    'a 360 x 800 phone in portrait': Size(360, 800),
  };

  for (final MapEntry(key: name, value: logicalSize) in screens.entries) {
    testWidgets('the controls fit $name', (WidgetTester tester) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = logicalSize * 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: ScrollablePositionedListPage()),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final screen = Offset.zero & logicalSize;
      for (final key in _buttonKeys) {
        final button = find.byKey(ValueKey<String>(key));
        expect(button, findsOneWidget, reason: key);
        await tester.ensureVisible(button);
        await tester.pump();
        final rect = tester.getRect(button);
        expect(
          screen.intersect(rect),
          rect,
          reason: '$key at $rect is not inside $screen',
        );
      }

      await tester.tap(find.byKey(const ValueKey<String>('Jump5000')));
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Last Item: 5000'), findsOneWidget);
    });
  }
}
