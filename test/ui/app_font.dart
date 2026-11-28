import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';

/// Loads Plus Jakarta Sans so text measures as it will on a phone.
Future<void> loadAppFont() async {
  await (FontLoader(AppType.fontFamily)
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Medium.ttf'))
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf')))
      .load();
}

/// Expects every one of [labels] to show in full, without ellipsis or a missing line.
void expectWhole(WidgetTester tester, Iterable<String> labels) {
  for (final label in labels) {
    final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
    expect(paragraph.didExceedMaxLines, isFalse, reason: label);
  }
}

/// Shows the next pumped frame [width] logical pixels wide at [textScale].
void phone(WidgetTester tester, {required double width, double textScale = 1}) {
  tester.view
    ..physicalSize = Size(width, 640)
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The phone widths every layout grid covers, in logical pixels.
const phoneWidths = [320.0, 360.0, 393.0, 412.0];

/// The text scales every layout grid covers.
const textScales = [1.0, 1.15, 1.3, 1.5, 2.0];

/// Text scales from 1.0 to 2.0 in 0.05 steps, for grids that decide row or column.
final fineTextScales = [for (var i = 0; i <= 20; i++) 1 + i / 20];

/// Expects no overflow and every text [within] (default: the screen) whole and inside its clips up to a scroll view; only a text holding [unbreakable] may break inside a word.
void expectTextWhole(
  WidgetTester tester, {
  Finder? within,
  String? unbreakable,
}) {
  expect(tester.takeException(), isNull);
  final texts = within == null
      ? find.byType(RichText)
      : find.descendant(of: within, matching: find.byType(RichText));
  for (final p in tester.renderObjectList<RenderParagraph>(texts)) {
    final text = p.text.toPlainText();
    expect(p.didExceedMaxLines, isFalse, reason: '"$text" lost a line');
    expect(
      p.getMaxIntrinsicHeight(p.size.width),
      lessThanOrEqualTo(p.size.height + 0.5),
      reason: '"$text" is clipped',
    );
    _expectInsideClips(p, text);
    if (unbreakable != null && text.contains(unbreakable)) continue;
    for (final word in text.split(RegExp(r'\s+'))) {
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

/// Expects [expectTextWhole] of [within], and every tap target on the screen at least 48 px.
Future<void> expectNothingCut(WidgetTester tester, {Finder? within}) async {
  expectTextWhole(tester, within: within);
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
}

void _expectInsideClips(RenderParagraph p, String text) {
  final rect = _onScreen(p, Offset.zero & p.size);
  for (var o = p.parent; o != null; o = o.parent) {
    if (o is RenderAbstractViewport) return;
    if (o is RenderBox && _clips(o)) {
      final clip = _onScreen(o, o.paintBounds).inflate(0.5);
      expect(
        clip.intersect(rect),
        rect,
        reason: '"$text" is clipped by ${o.runtimeType}',
      );
    }
  }
}

Rect _onScreen(RenderObject o, Rect rect) =>
    MatrixUtils.transformRect(o.getTransformTo(null), rect);

bool _clips(RenderBox o) => switch (o) {
  RenderClipRect() || RenderClipRRect() || RenderClipOval() => true,
  RenderClipPath() => true,
  RenderPhysicalModel(:final clipBehavior) => clipBehavior != Clip.none,
  RenderPhysicalShape(:final clipBehavior) => clipBehavior != Clip.none,
  _ => false,
};
