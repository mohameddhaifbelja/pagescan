import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// Grid columns, [most] down to one, keeping each cell at least [minCell] px of unscaled text wide.
int gridColumns(
  BuildContext context,
  double width, {
  required double minCell,
  int most = 3,
}) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  for (var n = most; n > 1; n--) {
    if ((width - (n - 1) * AppSpace.s12) / n / scale >= minCell) return n;
  }
  return 1;
}

/// Whether a row of text and buttons should stack: 24 scaled 16 px glyphs outrun the screen.
bool stackRows(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) * 24 >
    MediaQuery.sizeOf(context).width;

/// Whether the text scale is large enough that workspace rows wrap or stack.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.5;
