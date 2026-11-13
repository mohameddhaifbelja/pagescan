import 'package:flutter/widgets.dart';

/// Whether a grid drops to two columns: 16 scaled 16 px glyphs outrun the screen.
bool narrowForGrid(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) * 16 >
    MediaQuery.sizeOf(context).width;

/// Whether a row of text and buttons should stack: 24 scaled 16 px glyphs outrun the screen.
bool stackRows(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) * 24 >
    MediaQuery.sizeOf(context).width;

/// Whether the text scale is large enough that workspace rows wrap or stack.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.5;
