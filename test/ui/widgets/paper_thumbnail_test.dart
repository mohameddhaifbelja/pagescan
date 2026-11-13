import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/widgets/paper_thumbnail.dart';

import 'host.dart';

const _page = ColoredBox(key: Key('page'), color: Color(0xFFEEEEEE));

void main() {
  testWidgets('the thumbnail frames the page on a white card', (tester) async {
    await tester.pumpWidget(
      host(
        const SizedBox(
          width: 108,
          height: 144,
          child: PaperThumbnail(child: _page),
        ),
      ),
    );

    final decoration = decorationOf(tester, find.byType(PaperThumbnail));
    expect(decoration.color, AppColors.surface);
    expect(decoration.borderRadius, AppRadius.r16);
    expect(decoration.boxShadow, AppShadows.card);
    expect(
      tester.getSize(find.byKey(const Key('page'))),
      const Size(108 - 16, 144 - 16),
    );
  });

  testWidgets('a selected thumbnail gets a 4px accent ring', (tester) async {
    await tester.pumpWidget(
      host(const PaperThumbnail(selected: true, child: _page)),
    );

    final shadows = decorationOf(
      tester,
      find.byType(PaperThumbnail),
    ).boxShadow!;
    expect(
      shadows,
      contains(const BoxShadow(color: AppColors.accent, spreadRadius: 4)),
    );
    expect(shadows, containsAll(AppShadows.raised));
  });

  testWidgets('a selected thumbnail is announced as selected', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      host(const PaperThumbnail(selected: true, child: _page)),
    );

    expect(
      tester.getSemantics(find.byType(PaperThumbnail)),
      isSemantics(isSelected: true),
    );
    semantics.dispose();
  });
}
