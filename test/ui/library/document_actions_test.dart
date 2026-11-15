import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/library/document_actions.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

import '../app_font.dart';
import 'captured_log.dart';

class RefusingStore extends InMemoryDocumentStore {
  @override
  Future<void> delete(String id) async =>
      throw const FileSystemException('read-only', '/secret_zz/file');
}

class StaleStore extends InMemoryDocumentStore {
  @override
  Future<ScanDocument> save(ScanDocument document) async =>
      throw StateError('stale document');
}

Future<void> openActions(
  WidgetTester tester,
  InMemoryDocumentStore store,
  ScanDocument document,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDocumentActions(context, store, document),
            child: const Text('Actions'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Actions'));
  await tester.pumpAndSettle();
}

Future<void> chooseRename(WidgetTester tester, String typed) async {
  await tester.tap(find.text('Rename'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), typed);
  await tester.tap(find.widgetWithText(TextButton, 'Rename'));
  await tester.pumpAndSettle();
}

void main() {
  late InMemoryDocumentStore store;
  late ScanDocument lease;

  setUp(() async {
    store = InMemoryDocumentStore();
    lease = await store.create(name: 'Lease');
  });

  testWidgets('the sheet names the document and offers rename and delete', (
    tester,
  ) async {
    await openActions(tester, store, lease);
    expect(find.text('Lease'), findsOneWidget);
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('rename saves the trimmed name through the store', (
    tester,
  ) async {
    await openActions(tester, store, lease);
    await chooseRename(tester, '  Lease 2027  ');
    expect((await store.get(lease.id))!.name, 'Lease 2027');
  });

  testWidgets('rename refuses an empty name and keeps the dialog open', (
    tester,
  ) async {
    await openActions(tester, store, lease);
    await chooseRename(tester, '   ');
    expect(find.text('Enter a name'), findsOneWidget);
    expect((await store.get(lease.id))!.name, 'Lease');
  });

  testWidgets('delete asks first, then deletes through the store', (
    tester,
  ) async {
    await openActions(tester, store, lease);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete “Lease”?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(await store.get(lease.id), isNull);
  });

  testWidgets('cancelling the delete keeps the document', (tester) async {
    await openActions(tester, store, lease);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await store.get(lease.id), isNotNull);
  });

  testWidgets('a store that refuses the delete is reported', (tester) async {
    final refusing = RefusingStore();
    final doc = await refusing.create(name: 'Lease');
    await openActions(tester, refusing, doc);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Could not delete. Try again.'), findsOneWidget);
  });

  testWidgets('a refused delete logs its error type, never its path', (
    tester,
  ) async {
    final refusing = RefusingStore();
    final doc = await refusing.create(name: 'Lease');
    await openActions(tester, refusing, doc);
    final logged = await capturedLog(() async {
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
    });
    expect(logged, hasLength(1));
    expect(logged.single, contains('FileSystemException'));
    expect(logged.single, isNot(contains('secret_zz')));
  });

  testWidgets('a refused rename logs its error type only', (tester) async {
    final stale = StaleStore();
    final doc = await stale.create(name: 'Lease');
    await openActions(tester, stale, doc);
    final logged = await capturedLog(() => chooseRename(tester, 'Lease 2027'));
    expect(logged, hasLength(1));
    expect(logged.single, contains('StateError'));
    expect(logged.single, isNot(contains('Lease')));
  });

  testWidgets('a rename the store refuses is reported', (tester) async {
    final stale = StaleStore();
    final doc = await stale.create(name: 'Lease');
    await openActions(tester, stale, doc);
    await chooseRename(tester, 'Lease 2027');
    expect(find.text('Could not rename. Try again.'), findsOneWidget);
  });

  testWidgets('renaming a document deleted meanwhile is reported', (
    tester,
  ) async {
    await openActions(tester, store, lease);
    await store.delete(lease.id);
    await chooseRename(tester, 'Lease 2027');
    expect(find.text('Could not rename. Try again.'), findsOneWidget);
  });

  testWidgets('the rename dialog opens with the whole name selected', (
    tester,
  ) async {
    await openActions(tester, store, lease);
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(
      field.controller!.selection,
      const TextSelection(baseOffset: 0, extentOffset: 5),
    );
  });

  group('on a 320 x 568 phone with the real font', () {
    Future<void> choose(
      WidgetTester tester,
      String choice, {
      required double scale,
    }) async {
      await tester.runAsync(loadAppFont);
      const bars = FakeViewPadding(top: 48, bottom: 48);
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1
        ..padding = bars
        ..viewPadding = bars;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openActions(tester, store, lease);
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('the keyboard leaves the name field and both buttons whole '
          'and in reach at scale $scale', (tester) async {
        await choose(tester, 'Rename', scale: scale);
        tester.view
          ..viewInsets = const FakeViewPadding(bottom: 300)
          ..padding = const FakeViewPadding(top: 48);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final control in [
          find.byType(TextField),
          find.widgetWithText(TextButton, 'Cancel'),
          find.widgetWithText(TextButton, 'Rename'),
        ]) {
          await tester.ensureVisible(control);
          await tester.pump();
          expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
          expect(tester.getRect(control).bottom, lessThanOrEqualTo(268));
          expect(control.hitTestable(), findsOneWidget);
        }
        await expectNothingCut(tester, within: find.byType(AlertDialog));
      });
    }

    testWidgets('the delete warning reads in full at scale 2.0', (
      tester,
    ) async {
      await choose(tester, 'Delete', scale: 2);
      await expectNothingCut(
        tester,
        within: find.text(
          'Its pages are removed from this phone. This cannot be undone.',
        ),
      );
      for (final label in ['Cancel', 'Delete']) {
        final button = find.widgetWithText(TextButton, label);
        expect(button.hitTestable(), findsOneWidget);
      }
    });
  });

  group('the delete confirmation with the real font', () {
    Future<void> confirmDelete(
      WidgetTester tester,
      String name, {
      required Size size,
      required double scale,
    }) async {
      await tester.runAsync(loadAppFont);
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final doc = await store.create(name: name);
      await openActions(tester, store, doc);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
    }

    testWidgets('a short name shows whole in the title', (tester) async {
      await confirmDelete(
        tester,
        'Taxes',
        size: const Size(320, 568),
        scale: 2,
      );
      expectWhole(tester, ['Delete “Taxes”?']);
    });

    for (final (name, size, scale) in [
      ('Annual tax return papers 202', const Size(360, 640), 1.0),
      ('Car insurance', const Size(320, 568), 1.3),
    ]) {
      testWidgets('"$name" shows whole with both buttons in reach at '
          '${size.width.toInt()} x ${size.height.toInt()}, scale $scale', (
        tester,
      ) async {
        await confirmDelete(tester, name, size: size, scale: scale);
        expect(tester.takeException(), isNull);
        expectWhole(tester, ['Delete “$name”?']);
        for (final label in ['Cancel', 'Delete']) {
          final button = find.widgetWithText(TextButton, label);
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
          expect(tester.getRect(button).bottom, lessThanOrEqualTo(size.height));
          expect(button.hitTestable(), findsOneWidget);
        }
      });
    }
  });
}
