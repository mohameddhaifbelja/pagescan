import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/export/bar_layout.dart';
import 'package:pagescan/ui/export/export_done_screen.dart';
import 'package:pagescan/ui/export/page_size_field.dart';
import 'package:pagescan/ui/export/review_export_screen.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/widgets/buttons.dart';
import 'package:pagescan/ui/widgets/square_icon_button.dart';
import 'package:pagescan/ui/widgets/tap_surface.dart';

import '../app_font.dart';
import 'export_fakes.dart';

typedef Phone = ({double width, double height, double top, double bottom});

/// A pruned phone grid: the smallest and largest sizes and two between, each with different system bars.
const phones = <Phone>[
  (width: 320, height: 568, top: 24, bottom: 48),
  (width: 360, height: 640, top: 48, bottom: 48),
  (width: 393, height: 844, top: 48, bottom: 24),
  (width: 480, height: 960, top: 0, bottom: 0),
];

const scales = [1.0, 1.5, 2.0];
const keyboard = 300.0;
const longName = 'Rent contract for the flat on Baker Street signed March 2026';
const solidName = 'Rentcontractfortheflatonbakerstreetsigned2026';

/// The smallest page preview height that still counts as usable.
const usablePreview = 120.0;

late Directory tmp;

void show(
  WidgetTester tester,
  Phone phone,
  double scale, {
  bool typing = false,
}) {
  tester.view
    ..physicalSize = Size(phone.width, phone.height)
    ..devicePixelRatio = 1
    ..viewPadding = FakeViewPadding(top: phone.top, bottom: phone.bottom)
    ..padding = FakeViewPadding(
      top: phone.top,
      bottom: typing ? 0 : phone.bottom,
    )
    ..viewInsets = FakeViewPadding(bottom: typing ? keyboard : 0);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
}

Rect _onScreen(RenderObject o) =>
    MatrixUtils.transformRect(o.getTransformTo(null), o.paintBounds);

/// Expects no overflow and every text whole; only a text holding [unbreakable] may break inside a word.
void expectTextWhole(WidgetTester tester, {String? unbreakable}) {
  expect(tester.takeException(), isNull);
  final texts = tester.renderObjectList<RenderParagraph>(find.byType(RichText));
  for (final p in texts) {
    final text = p.text.toPlainText();
    expect(p.didExceedMaxLines, isFalse, reason: '"$text" lost a line');
    expect(
      p.getMaxIntrinsicHeight(p.size.width),
      lessThanOrEqualTo(p.size.height + 0.5),
      reason: '"$text" is clipped',
    );
    if (unbreakable != null && text.contains(unbreakable)) continue;
    for (final word in text.split(' ')) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: p.text.style),
        textDirection: TextDirection.ltr,
        textScaler: p.textScaler,
      )..layout();
      expect(
        painter.width,
        lessThanOrEqualTo(p.size.width + 0.5),
        reason: '"$word" in "$text" is broken across lines',
      );
      painter.dispose();
    }
  }
}

/// Expects every text to stay where it is over two more frames.
Future<void> expectSteady(WidgetTester tester) async {
  List<Rect> texts() => [
    for (final p in tester.renderObjectList(find.byType(RichText)))
      _onScreen(p),
  ];
  final before = texts();
  await tester.pump();
  await tester.pump();
  expect(texts(), before);
}

/// Expects each of [controls] to scroll whole into [safe], take a tap there and be at least 48 px.
Future<void> expectReachable(
  WidgetTester tester,
  Map<String, Finder> controls,
  Rect safe,
) async {
  for (final MapEntry(key: name, value: control) in controls.entries) {
    await tester.ensureVisible(control);
    await tester.pump();
    final rect = tester.getRect(control);
    expect(
      safe.inflate(0.5).intersect(rect),
      rect,
      reason: '$name is not whole inside $safe',
    );
    expect(control.hitTestable(), findsOneWidget, reason: '$name takes no tap');
    expect(
      rect.shortestSide,
      greaterThanOrEqualTo(48),
      reason: '$name is small',
    );
  }
  expect(tester.takeException(), isNull);
}

Future<void> expectFits(
  WidgetTester tester,
  Map<String, Finder> controls,
  Rect safe, {
  String? unbreakable,
}) async {
  expectTextWhole(tester, unbreakable: unbreakable);
  await expectSteady(tester);
  await expectReachable(tester, controls, safe);
}

/// The height of the page preview that can be on screen at once.
Future<double> previewInView(WidgetTester tester, Rect safe) async {
  await tester.ensureVisible(find.byType(PageView));
  await tester.pump();
  var seen = safe.intersect(tester.getRect(find.byType(PageView)));
  for (final view in find.byType(SingleChildScrollView).evaluate()) {
    seen = seen.intersect(_onScreen(view.renderObject!));
  }
  return seen.height;
}

Rect safeOf(Phone phone, {bool typing = false}) => Rect.fromLTRB(
  0,
  phone.top,
  phone.width,
  phone.height - (typing ? keyboard : phone.bottom),
);

Finder surface(String label) => find
    .ancestor(of: find.text(label), matching: find.byType(TapSurface))
    .first;

Finder button(String label) => find.widgetWithText(TextButton, label);

Map<String, Finder> reviewControls() => {
  'Back': find.byType(SquareIconButton),
  'File name': find.byType(TextField),
  'PDF': surface('PDF'),
  'Images': surface('Images'),
  'Page size': find.byType(PageSizeField),
  'Save': find.byType(TintButton),
  'Share': find.byType(PrimaryButton),
};

Future<({FakeExport export, FakeSharer sharer})> pumpReview(
  WidgetTester tester, {
  int pages = 2,
  PageSizeChoice size = const AutoPageSize(),
  String name = 'Rent contract',
  bool images = false,
}) async {
  final fakes = (export: FakeExport(), sharer: FakeSharer());
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: ReviewExportScreen(
        document: ScanDocument(
          id: 'doc-0',
          name: name,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
          pageSize: size,
          pages: documentOf(pages).pages,
        ),
        store: InMemoryDocumentStore(),
        flattener: FakePageFlattener(),
        export: fakes.export.call,
        sharer: fakes.sharer,
        saver: FakeSaver(),
        previewDirectory: tmp,
        onBack: () {},
        onDone: (_) {},
      ),
    ),
  );
  if (images) await tapInView(tester, find.text('Images'));
  return fakes;
}

Future<void> tapInView(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Taps Share and expects the bar it changes to show without scrolling: whole inside the safe area, or from its top where it is taller.
Future<void> share(WidgetTester tester, Phone phone) async {
  await tester.tap(find.byType(PrimaryButton));
  await tester.pumpAndSettle();
  final safe = safeOf(phone);
  final bar = tester.getRect(
    find.ancestor(of: find.byType(FitRow), matching: find.byType(Column)).first,
  );
  if (bar.height > safe.height) {
    expect(bar.top, moreOrLessEquals(safe.top, epsilon: 0.5));
  } else {
    expect(safe.inflate(0.5).intersect(bar), bar, reason: 'bar outside $safe');
  }
}

Future<void> expectReviewFits(
  WidgetTester tester,
  Phone phone, {
  Map<String, Finder> more = const {},
  bool typing = false,
}) async {
  final safe = safeOf(phone, typing: typing);
  await expectFits(tester, {...reviewControls(), ...more}, safe);
  expect(
    await previewInView(tester, safe),
    greaterThanOrEqualTo(usablePreview),
  );
}

Future<void> pumpDone(
  WidgetTester tester,
  Phone phone, {
  required ExportFormat format,
  required ExportDestination destination,
  required String name,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: ExportDoneScreen(
        files: (format: format, paths: ['/x/1.jpg', '/x/2.jpg'], pageCount: 2),
        fileName: name,
        destination: destination,
        onShareAgain: () {},
        onScanAnother: () {},
        onBackToScans: () {},
      ),
    ),
  );
  await expectFits(
    tester,
    {
      'Share again': surface('Share again'),
      'Scan something else': find.byType(PrimaryButton),
      'Back to your scans': surface('Back to your scans'),
    },
    safeOf(phone),
    unbreakable: solidName,
  );
}

final states = <String, Future<void> Function(WidgetTester, Phone, double)>{
  'review of 2 pages as images, A4, a long name': (tester, phone, _) async {
    await pumpReview(
      tester,
      size: const FixedPageSize(A4()),
      name: longName,
      images: true,
    );
    expect(find.text('Share images'), findsOneWidget);
    await expectReviewFits(tester, phone);
  },
  'review of 12 pages as a PDF, custom size, a name without spaces':
      (tester, phone, _) async {
        await pumpReview(
          tester,
          pages: 12,
          size: FixedPageSize(CustomPageSize(1000, 1000)),
          name: solidName,
        );
        await expectReviewFits(tester, phone);
      },
  'review of 1 page as a PDF, Letter': (tester, phone, _) async {
    await pumpReview(tester, pages: 1, size: const FixedPageSize(Letter()));
    await expectReviewFits(tester, phone);
  },
  'review with the keyboard on the file name': (tester, phone, scale) async {
    await pumpReview(tester, name: longName);
    await tester.showKeyboard(find.byType(TextField));
    show(tester, phone, scale, typing: true);
    await tester.pumpAndSettle();
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    await expectReviewFits(tester, phone, typing: true);
  },
  'page size choices, then the custom size with the keyboard':
      (tester, phone, scale) async {
        await pumpReview(tester);
        await tapInView(tester, find.byType(PageSizeField));
        await expectFits(tester, {
          for (final option in ['Auto', 'A4', 'Letter', 'Custom'])
            option: find.widgetWithText(ListTile, option),
        }, safeOf(phone));

        await tapInView(tester, find.text('Custom'));
        final dialog = {
          'Width': find.byKey(const Key('custom-width')),
          'Height': find.byKey(const Key('custom-height')),
          'Cancel': button('Cancel'),
          'OK': button('OK'),
        };
        await expectFits(tester, dialog, safeOf(phone));

        await tester.showKeyboard(dialog['Width']!);
        await tester.enterText(dialog['Width']!, '0');
        show(tester, phone, scale, typing: true);
        await tapInView(tester, dialog['OK']!);
        expect(find.text('Enter 1 to 1000 mm'), findsOneWidget);
        await expectFits(tester, dialog, safeOf(phone, typing: true));
      },
  'review while preparing pages': (tester, phone, _) async {
    final fakes = await pumpReview(tester);
    fakes.export.next = (onPage) {
      onPage!(1, 2);
      return Completer<ExportedFiles>().future;
    };
    await share(tester, phone);
    expect(find.text('Preparing page 1 of 2'), findsOneWidget);
    await expectReviewFits(tester, phone, more: {'Cancel': button('Cancel')});
  },
  'review while sending images': (tester, phone, _) async {
    final fakes = await pumpReview(tester, images: true);
    fakes.sharer.open = Completer<bool>();
    await share(tester, phone);
    expect(find.text('Opening the share sheet'), findsOneWidget);
    await expectReviewFits(tester, phone);
  },
  'review with a failure message': (tester, phone, _) async {
    final fakes = await pumpReview(tester);
    fakes.export.next = (_) async => throw const FileSystemException('full');
    await share(tester, phone);
    await expectReviewFits(
      tester,
      phone,
      more: {'Try again': button('Try again')},
    );
  },
  'done after saving images with a long name': (tester, phone, _) => pumpDone(
    tester,
    phone,
    format: ExportFormat.images,
    destination: ExportDestination.downloads,
    name: longName,
  ),
  'done after saving a PDF': (tester, phone, _) => pumpDone(
    tester,
    phone,
    format: ExportFormat.pdf,
    destination: ExportDestination.downloads,
    name: 'Rent contract',
  ),
  'done after sharing a PDF with a name without spaces': (tester, phone, _) =>
      pumpDone(
        tester,
        phone,
        format: ExportFormat.pdf,
        destination: ExportDestination.shared,
        name: solidName,
      ),
};

void main() {
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('export_grid');
    final folder = tmp;
    // Registered before any pump, so it runs after the tree is torn down.
    addTearDown(() => folder.deleteSync(recursive: true));
  });

  for (final phone in phones) {
    for (final scale in scales) {
      for (final MapEntry(key: state, value: run) in states.entries) {
        testWidgets('${phone.width.round()} x ${phone.height.round()}, bars '
            '${phone.top.round()}/${phone.bottom.round()}, text scale $scale: '
            '$state', (tester) async {
          await tester.runAsync(loadAppFont);
          show(tester, phone, scale);
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await run(tester, phone, scale);
        });
      }
    }
  }
}
