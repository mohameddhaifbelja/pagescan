import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/library/document_actions.dart';

class RefusingStore extends InMemoryDocumentStore {
  @override
  Future<void> delete(String id) async =>
      throw const FileSystemException('read-only', '/docs');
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
}
