import 'package:clipkit/core/models/skipped_file.dart';
import 'package:clipkit/features/shared/skipped_files_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows nothing when there is nothing skipped', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SkippedFilesList(skippedFiles: const [], onClear: () {}),
      ),
    );

    expect(find.byType(Card), findsNothing);
  });

  testWidgets('lists skipped files and clears on tap', (tester) async {
    var cleared = false;
    await tester.pumpWidget(
      MaterialApp(
        home: SkippedFilesList(
          skippedFiles: const [
            SkippedFile(path: 'C:/in/broken.mkv', reason: 'ffprobe failed'),
          ],
          onClear: () => cleared = true,
        ),
      ),
    );

    expect(find.textContaining('broken.mkv'), findsOneWidget);
    expect(find.textContaining('ffprobe failed'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    expect(cleared, isTrue);
  });
}
