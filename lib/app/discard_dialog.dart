import 'package:flutter/material.dart';

/// Asks whether [photos] photos not yet made into pages may be deleted; true means discard.
Future<bool> confirmDiscard(BuildContext context, int photos) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) {
      Widget button(String label, bool discard) => TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => Navigator.pop(context, discard),
        child: Text(label),
      );
      return AlertDialog(
        // Large text on a short phone scrolls instead of cutting the body.
        scrollable: true,
        title: Text(
          photos == 1 ? 'Discard 1 photo?' : 'Discard $photos photos?',
        ),
        content: Text(
          photos == 1 ? 'It is not a page yet.' : 'They are not pages yet.',
        ),
        actions: [button('Keep', false), button('Discard', true)],
      );
    },
  );
  return answer ?? false;
}
