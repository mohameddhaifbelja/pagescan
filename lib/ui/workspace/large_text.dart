import 'package:flutter/widgets.dart';

/// Whether the text scale is large enough that workspace rows wrap or stack.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.5;
