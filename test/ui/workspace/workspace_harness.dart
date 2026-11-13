import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import 'checking_store.dart';
import 'fakes.dart';

export 'finders.dart';

/// A workspace under test: its store, flattener, temp folder and the callbacks it made.
class Harness {
  Harness(this.dir);

  final Directory dir;
  final store = CheckingStore();
  final flattener = WritingFlattener();
  final calls = <String>[];
  late ScanDocument doc;

  /// Seeds a document holding pages [ids] and shows its workspace.
  Future<void> pump(
    WidgetTester tester,
    List<String> ids, {
    DocumentStatus status = DocumentStatus.draft,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    doc = await store.seed(
      ScanDocument(
        id: '',
        name: 'Rent contract',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        pageSize: const AutoPageSize(),
        status: status,
        pages: [
          for (final id in ids)
            realPage(dir, id, withOriginal: status == DocumentStatus.draft),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: WorkspaceScreen(
          store: store,
          flattener: flattener,
          previewDirectory: Directory('${dir.path}/previews'),
          documentId: doc.id,
          onBack: () => calls.add('back'),
          onAddPage: (after) => calls.add('add $after'),
          onRetake: (id) => calls.add('retake $id'),
          onRedoCorners: (id) => calls.add('corners $id'),
          onReviewExport: () => calls.add('export'),
        ),
      ),
    );
    await tester.pump();
  }

  /// What the store holds now.
  Future<ScanDocument> stored() async => (await store.get(doc.id))!;

  /// The page ids the store holds, in order.
  Future<List<String>> storedIds() async => [
    for (final p in (await stored()).pages) p.id,
  ];
}

/// Lets a shown snack bar slide in, time out and slide away.
Future<void> outlastUndo(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}
