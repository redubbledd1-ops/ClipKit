import 'package:flutter_test/flutter_test.dart';

import 'package:clipkit/app.dart';

void main() {
  testWidgets('App shows the convert screen on launch', (tester) async {
    await tester.pumpWidget(const ClipKitApp());

    expect(find.text('ClipKit'), findsOneWidget);
    expect(find.text('Drag & drop files here to convert'), findsOneWidget);
  });
}
