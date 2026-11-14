import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/workspace/fit_or_scroll.dart';

const _header = Key('header');
const _pages = Key('pages');
const _tools = Key('tools');

/// A 300 x 400 scroll view around a 50 high header, 200 of pages and tools [toolsHeight] high, with at least [minPages] of pages showing.
Future<void> _pump(
  WidgetTester tester, {
  required double toolsHeight,
  double minPages = 100,
}) {
  return tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 300,
          height: 400,
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: FitOrScroll(
                height: box.maxHeight,
                minPages: minPages,
                header: const SizedBox(key: _header, height: 50),
                pages: const SingleChildScrollView(
                  key: _pages,
                  primary: false,
                  child: SizedBox(height: 200),
                ),
                tools: SizedBox(key: _tools, height: toolsHeight),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

double _scrollRange(WidgetTester tester) => tester
    .state<ScrollableState>(find.byType(Scrollable).first)
    .position
    .maxScrollExtent;

RenderFitOrScroll _render(WidgetTester tester) =>
    tester.renderObject(find.byType(FitOrScroll));

void main() {
  testWidgets('pages fill the room between the header and tools that fit', (
    tester,
  ) async {
    await _pump(tester, toolsHeight: 100);

    expect(_render(tester).fits, isTrue);
    expect(tester.getSize(find.byType(FitOrScroll)), const Size(300, 400));
    expect(tester.getSize(find.byKey(_pages)), const Size(300, 250));
    expect(tester.getSize(find.byKey(_header)).width, 300);
    expect(tester.getRect(find.byKey(_tools)).bottom, 500);
    expect(_scrollRange(tester), 0);
  });

  testWidgets('long pages scroll between a header and tools that fit', (
    tester,
  ) async {
    await _pump(tester, toolsHeight: 250);

    expect(_render(tester).fits, isTrue);
    expect(tester.getSize(find.byKey(_pages)).height, 100);
    expect(_scrollRange(tester), 0);
    final pages = find.descendant(
      of: find.byKey(_pages),
      matching: find.byType(Scrollable),
    );
    expect(tester.state<ScrollableState>(pages).position.maxScrollExtent, 100);
  });

  testWidgets(
    'one pixel too little room lets everything scroll at full height',
    (tester) async {
      await _pump(tester, toolsHeight: 251);

      expect(_render(tester).fits, isFalse);
      expect(tester.getSize(find.byKey(_pages)).height, 200);
      expect(tester.getSize(find.byType(FitOrScroll)).height, 501);
      expect(_scrollRange(tester), 101);
    },
  );

  testWidgets(
    'a change of tools height or of the least pages height switches the layout',
    (tester) async {
      await _pump(tester, toolsHeight: 100);
      await _pump(tester, toolsHeight: 300);
      expect(_render(tester).fits, isFalse);

      await _pump(tester, toolsHeight: 300, minPages: 50);
      expect(_render(tester).fits, isTrue);
      expect(tester.getSize(find.byKey(_pages)).height, 50);
    },
  );

  testWidgets('taps reach each child where it is drawn', (tester) async {
    final taps = <String>[];
    Widget box(String name) => GestureDetector(
      onTap: () => taps.add(name),
      child: const ColoredBox(color: Colors.black, child: SizedBox(height: 60)),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: FitOrScroll(
              height: 240,
              minPages: 60,
              header: box('header'),
              pages: box('pages'),
              tools: box('tools'),
            ),
          ),
        ),
      ),
    );

    await tester.tapAt(const Offset(150, 30));
    await tester.tapAt(const Offset(150, 120));
    await tester.tapAt(const Offset(150, 210));

    expect(taps, ['header', 'pages', 'tools']);
  });
}
