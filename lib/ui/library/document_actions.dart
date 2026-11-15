import 'dart:developer';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/document_store.dart';
import '../../core/model/scan_document.dart';
import '../theme/tokens.dart';

enum _Action { rename, delete }

/// Offers Rename and Delete for [document] in a sheet and applies the choice through [store].
Future<void> showDocumentActions(
  BuildContext context,
  DocumentStore store,
  ScanDocument document,
) async {
  final action = await showModalBottomSheet<_Action>(
    context: context,
    builder: (_) => _ActionSheet(name: document.name),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _Action.rename:
      final name = await showDialog<String>(
        context: context,
        builder: (_) => _RenameDialog(name: document.name),
      );
      if (name == null || name == document.name || !context.mounted) return;
      await _attempt(context, 'Could not rename. Try again.', () async {
        final latest = await store.get(document.id);
        if (latest == null) throw StateError('${document.id} is gone');
        await store.save(latest.rename(name));
      });
    case _Action.delete:
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _DeleteDialog(name: document.name),
      );
      if (confirmed != true || !context.mounted) return;
      await _attempt(
        context,
        'Could not delete. Try again.',
        () => store.delete(document.id),
      );
  }
}

/// Runs [change] and tells the user [failure] if the store refuses it.
Future<void> _attempt(
  BuildContext context,
  String failure,
  Future<void> Function() change,
) async {
  if (!await _refused(failure, change) || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure)));
}

/// Runs [change]; true, after logging, when the store throws.
Future<bool> _refused(String failure, Future<void> Function() change) async {
  try {
    await change();
    return false;
  } on StateError catch (error, stack) {
    log(failure, name: 'library', error: error, stackTrace: stack);
    return true;
  } on FileSystemException catch (error, stack) {
    log(failure, name: 'library', error: error, stackTrace: stack);
    return true;
  }
}

class _ActionSheet extends StatelessWidget {
  const _ActionSheet({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.s24,
                0,
                AppSpace.s24,
                AppSpace.s8,
              ),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.title.copyWith(color: AppColors.ink),
              ),
            ),
            _choice(context, Icons.edit_outlined, 'Rename', _Action.rename),
            _choice(context, Icons.delete_outline, 'Delete', _Action.delete),
          ],
        ),
      ),
    );
  }

  Widget _choice(
    BuildContext context,
    IconData icon,
    String label,
    _Action action,
  ) {
    final color = action == _Action.delete ? AppColors.danger : AppColors.ink;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s24),
      leading: Icon(icon, color: color),
      title: Text(label, style: AppType.body.copyWith(color: color)),
      onTap: () => Navigator.pop(context, action),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(
    text: widget.name,
  )..selection = TextSelection(baseOffset: 0, extentOffset: widget.name.length);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name');
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Rename'),
      // The buttons scroll with the field: pinned, they leave it no room above the keyboard.
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s24,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(labelText: 'Name', errorText: _error),
          ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: AppSpace.s8,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(onPressed: _submit, child: const Text('Rename')),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(
        'Delete “$name”?',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      content: const Text(
        'Its pages are removed from this phone. This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    );
  }
}
