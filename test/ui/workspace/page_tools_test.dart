import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/ui/workspace/page_tools.dart';

import '../widgets/host.dart';
import 'fakes.dart';

void main() {
  late Directory dir;
  late List<String> calls;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('page_tools_test');
    calls = [];
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pumpTools(WidgetTester tester, DocPage page) =>
      tester.pumpWidget(
        host(
          PageTools(
            page: page,
            onFilter: (f) => calls.add(f.name),
            onCorners: () => calls.add('corners'),
            onRetake: () => calls.add('retake'),
            onTurnLeft: () => calls.add('left'),
            onTurnRight: () => calls.add('right'),
            onDelete: () => calls.add('delete'),
          ),
        ),
      );

  testWidgets('the filter row shows the page filter and picks another', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpTools(tester, realPage(dir, 'a', filter: ScanFilter.enhance));

    expect(
      tester.getSemantics(find.text('Enhance')),
      isSemantics(isSelected: true),
    );
    semantics.dispose();
    await tester.tap(find.text('Gray'));
    await tester.tap(find.text('B&W'));

    expect(calls, ['grayscale', 'blackWhite']);
  });

  testWidgets('each tool calls back', (tester) async {
    await pumpTools(tester, realPage(dir, 'a'));

    for (final label in [
      'Corners',
      'Retake',
      'Turn left',
      'Turn right',
      'Delete',
    ]) {
      await tester.tap(find.text(label));
    }

    expect(calls, ['corners', 'retake', 'left', 'right', 'delete']);
  });

  testWidgets('corners without the original photo are disabled and say why', (
    tester,
  ) async {
    await pumpTools(tester, realPage(dir, 'a', withOriginal: false));

    await tester.tap(find.text('Corners'));
    await tester.pump(const Duration(seconds: 1));

    expect(calls, isEmpty);
    expect(find.text(cornersUnavailable), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 2));
  });
}
