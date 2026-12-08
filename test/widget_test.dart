import 'package:flutter_test/flutter_test.dart';

import 'package:clipkit/app.dart';

void main() {
  testWidgets('App shows the convert screen on launch', (tester) async {
    await tester.pumpWidget(const ClipKitApp());

    expect(find.text('ClipKit — Convert'), findsOneWidget);
    // IndexedStack keeps Convert/Compress/Crop mounted at once, so the
    // shared library's empty state shows on each of their panels.
    expect(find.text('Drag & drop files here'), findsWidgets);
  });
}
