import 'package:flutter/widgets.dart';

/// Whether text is scaled past 1.5x, where rows give way to stacks.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 24;
