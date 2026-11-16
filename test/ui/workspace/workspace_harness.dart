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

  /// The page ids stored when each of [calls] was made.
  final idsAtCall = <List<String>>[];
  late ScanDocument doc;

  /// Seeds a document holding pages [ids], with their original photos when [originals], and shows its workspace on a screen tall enough for the header and three pages.
  Future<void> pump(
    WidgetTester tester,
    List<String> ids, {
    bool originals = true,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    doc = await store.seed(
      ScanDocument(
        id: '',
        name: 'Rent contract',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        pageSize: const AutoPageSize(),
        pages: [
          for (final id in ids) realPage(dir, id, withOriginal: originals),
        ],
      ),
    );
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: screen()));
    await tester.pump();
  }

  /// The workspace of [doc], recording its callbacks; [onBack] replaces the recorded back.
  WorkspaceScreen screen({VoidCallback? onBack}) => WorkspaceScreen(
    store: store,
    flattener: flattener,
    previewDirectory: Directory('${dir.path}/previews'),
    documentId: doc.id,
    onBack: onBack ?? () => _call('back'),
    onAddPage: (after) => _call('add $after'),
    onRetake: (id) => _call('retake $id'),
    onRedoCorners: (id) => _call('corners $id'),
    onReviewExport: () => _call('export'),
  );

  void _call(String call) {
    calls.add(call);
    idsAtCall.add(store.savedIds[doc.id]!);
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
