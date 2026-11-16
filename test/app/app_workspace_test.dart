import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import '../ui/workspace/finders.dart';
import 'app_fakes.dart';
import 'app_harness.dart';

void main() {
  late Directory dir;
  late AppHarness h;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('app_workspace');
    h = AppHarness(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> openWorkspace(WidgetTester tester, String name) async {
    await h.pump(tester);
    await h.tapText(tester, name);
    expect(find.byType(WorkspaceScreen), findsOneWidget);
  }

  testWidgets('an added page lands after the selected one', (tester) async {
    final doc = await h.seed('Rent contract', ['a', 'b', 'c']);
    await openWorkspace(tester, 'Rent contract');
    await h.nextShot(tester, 'shot');

    await h.tap(tester, tile('a'));
    await h.tapText(tester, 'Add after');
    await h.shoot(tester);
    expect(find.text('Adjust page 2'), findsOneWidget);
    await h.tapText(tester, 'Flatten page');

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(h.routes.depth, 2);
    final ids = await h.pageIds(doc.id);
    expect([ids[0], ...ids.skip(2)], ['a', 'b', 'c']);
    expect(ids, hasLength(4));
  });

  testWidgets('a retake replaces the page in place', (tester) async {
    final doc = await h.seed('Rent contract', ['a', 'b', 'c']);
    final old = doc.pages[1];
    await openWorkspace(tester, 'Rent contract');
    await h.nextShot(tester, 'shot');

    await tapPage(tester, 'b');
    await tester.pumpAndSettle();
    await h.tapText(tester, 'Retake');
    await h.shoot(tester);
    expect(find.text('Adjust page 2'), findsOneWidget);
    await h.tapText(tester, 'Flatten page');

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    final page = (await h.store.get(doc.id))!.pages[1];
    expect(await h.pageIds(doc.id), ['a', 'b', 'c']);
    expect(page.originalPath, isNot(old.originalPath));
    expect(page.flatPath, isNot(old.flatPath));
  });

  testWidgets('redone corners keep the page and its photo', (tester) async {
    final doc = await h.seed('Rent contract', ['a', 'b']);
    final old = doc.pages[0];
    await openWorkspace(tester, 'Rent contract');
    await tester.runAsync(() => precache(old.originalPath!));

    await h.tap(tester, tile('a'));
    await h.tapText(tester, 'Corners');
    expect(find.text('Adjust page 1'), findsOneWidget);
    expect(h.detector.calls, 0, reason: 'starts from the stored outline');
    await h.tapText(tester, 'Flatten page');

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    final page = (await h.store.get(doc.id))!.pages[0];
    expect(await h.pageIds(doc.id), ['a', 'b']);
    expect(page.originalPath, old.originalPath);
    expect(page.flatPath, isNot(old.flatPath));
  });
}
