import 'package:flutter/widgets.dart';

/// Whether text is scaled past 1.5x, where the grid drops a column.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 24;

/// Whether a row of text and buttons should stack: 24 scaled 16 px glyphs outrun the screen.
bool stackRows(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) * 24 >
    MediaQuery.sizeOf(context).width;
