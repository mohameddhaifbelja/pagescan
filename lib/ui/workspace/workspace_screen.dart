import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/document_store.dart';
import '../../core/model/doc_page.dart';
import '../../core/model/scan_document.dart';
import '../../core/page_flattener.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/large_text.dart';
import 'document_edits.dart';
import 'empty_workspace.dart';
import 'page_grid.dart';
import 'page_tools.dart';
import 'preview_cache.dart';
import 'workspace_dialogs.dart';
import 'workspace_header.dart';

/// One document's pages to select, filter, turn, retake, reorder and delete, saved after every change.
class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({
    super.key,
    required this.store,
    required this.flattener,
    required this.previewDirectory,
    required this.documentId,
    required this.onBack,
    required this.onAddPage,
    required this.onRetake,
    required this.onRedoCorners,
    required this.onReviewExport,
  });

  final DocumentStore store;
  final PageFlattener flattener;

  /// Where rendered previews are cached; the app's temporary directory is a good home.
  final Directory previewDirectory;
  final String documentId;
  final VoidCallback onBack;

  /// Scan a new page into the document after page [afterIndex]; -1 means first.
  final ValueChanged<int> onAddPage;
  final ValueChanged<String> onRetake;
  final ValueChanged<String> onRedoCorners;
  final VoidCallback onReviewExport;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

/// Bar width, in unscaled text pixels, below which Finish stacks over Review and export; measured with the app font.
const _barOneRowWidth = 232;

/// Shown when the document was deleted elsewhere.
const documentGone = 'This document was deleted.';

/// Shown when an edit could not be saved because the document kept changing elsewhere.
const saveFailed = 'Could not save the change: the document changed elsewhere.';

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  late final _previews = PreviewCache(
    flattener: widget.flattener,
    directory: widget.previewDirectory,
  );
  late final StreamSubscription<void> _changes;

  ScanDocument? _document;
  String? _selectedId;
  final _toolsKey = GlobalKey();
  Future<void> _saves = Future.value();
  var _pendingSaves = 0;
  var _left = false;
  var _leaving = false;

  /// Messages whose snack bar has not closed, to show again when leaving clears the snack bars.
  final _unclosed = <Object, String>{};
  var _reloadTicket = 0;

  /// Pages deleted on screen whose undo window is still open; the store keeps them, and their files, until it closes.
  final _deleting = <String>{};

  @override
  void initState() {
    super.initState();
    _changes = widget.store.changes.listen((_) => _reload());
    _reload();
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }

  /// Shows the stored document, unless a newer reload or an unsaved edit has overtaken this one.
  Future<void> _reload() async {
    final ticket = ++_reloadTicket;
    final ScanDocument? document;
    try {
      document = await widget.store.get(widget.documentId);
    } on FileSystemException catch (error) {
      if (!mounted || ticket != _reloadTicket) return;
      if (_document == null) {
        return _leave('Could not open this document. ${error.message}');
      }
      return _tell('Could not reload this document. ${error.message}');
    }
    if (!mounted || ticket != _reloadTicket || _pendingSaves > 0) return;
    if (document == null) return _leave(documentGone);
    setState(() => _document = document);
  }

  void _leave(String message) {
    if (_left) return;
    _left = true;
    _tell(message);
    widget.onBack();
  }

  /// Shows [edit] at once and saves it on top of whatever the store holds, one save at a time; once all saves are done, shows what is stored; true when [edit] was saved.
  Future<bool> _apply(DocumentEdit edit) async {
    if (mounted) setState(() => _document = edit(_document!));
    _pendingSaves++;
    final save = _saves.then(
      (_) => saveEdit(widget.store, widget.documentId, edit),
    );
    _saves = save.then<void>((_) {}, onError: (Object _) {});
    var saved = false;
    try {
      await save;
      saved = true;
    } on StateError {
      if (mounted) _tell(saveFailed);
    } on FileSystemException catch (error) {
      if (mounted) _tell('Could not save the change. ${error.message}');
    } finally {
      _pendingSaves--;
    }
    if (mounted && _pendingSaves == 0) await _reload();
    return saved;
  }

  void _tell(String message) {
    if (!mounted) return;
    final shown = Object();
    _unclosed[shown] = message;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)))
        .closed
        .then((_) => _unclosed.remove(shown));
  }

  void _delete(DocPage page, int number) {
    setState(() {
      _deleting.add(page.id);
      _selectedId = null;
    });
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final undo = SnackBarAction(
      label: 'Undo',
      onPressed: () {
        if (mounted) setState(() => _deleting.remove(page.id));
      },
    );
    messenger
        .showSnackBar(
          SnackBar(
            content: Text('Page $number deleted'),
            persist: false,
            action: undo,
          ),
        )
        .closed
        .then((reason) {
          if (reason != SnackBarClosedReason.action) _remove(page.id);
        });
  }

  /// Saves the removal of page [pageId] if it is still in its undo window; a failed save shows the page again.
  Future<void> _remove(String pageId) async {
    if (!_deleting.remove(pageId)) return;
    if (await _apply(onPage(pageId, (d) => d.removePage(pageId)))) {
      _previews.forget(pageId);
    }
  }

  /// Closes every undo window, keeping other messages, saves the removals and waits for all saves, so the next screen reads what this one shows.
  Future<void> _saveRemovals() async {
    final unclosed = [..._unclosed.values];
    _unclosed.clear();
    ScaffoldMessenger.of(context).clearSnackBars();
    unclosed.forEach(_tell);
    await Future.wait([
      for (final id in [..._deleting]) _remove(id),
    ]);
    await _saves;
  }

  /// Runs [go] once every removal is saved; taps while it waits are ignored.
  Future<void> _leaveFor(VoidCallback go) async {
    if (_leaving) return;
    setState(() => _leaving = true);
    try {
      await _saveRemovals();
      if (mounted) go();
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  /// Selects or unselects page [pageId]; at large text the tools then scroll into view.
  void _select(String pageId) {
    setState(() => _selectedId = _selectedId == pageId ? null : pageId);
    if (_selectedId == null || !isLargeText(context)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tools = _toolsKey.currentContext;
      if (tools == null) return;
      Scrollable.ensureVisible(
        tools,
        duration: const Duration(milliseconds: 250),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  Future<void> _addPage() => _leaveFor(() {
    final pages = _document!.pages;
    final selected = pages.indexWhere((p) => p.id == _selectedId);
    widget.onAddPage(selected == -1 ? pages.length - 1 : selected);
  });

  Future<void> _rename(ScanDocument document) async {
    final name = await showRenameDialog(context, document.name);
    if (name == null || name == document.name || !mounted) return;
    await _apply((d) => d.rename(name));
  }

  Future<void> _finish() async {
    if (!await confirmFinish(context) || !mounted) return;
    await _saveRemovals();
    await _apply((d) => d.finish());
  }

  @override
  Widget build(BuildContext context) {
    final document = _document;
    return PopScope(
      canPop: _deleting.isEmpty && !_leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leaveFor(widget.onBack);
      },
      child: Scaffold(
        backgroundColor: AppColors.ground,
        resizeToAvoidBottomInset: false,
        body: IgnorePointer(
          ignoring: _leaving,
          child: SafeArea(
            child: document == null
                ? const Center(child: CircularProgressIndicator())
                : _workspace(document),
          ),
        ),
        bottomNavigationBar: document == null
            ? null
            : IgnorePointer(
                ignoring: _leaving,
                child: SafeArea(
                  top: false,
                  child: _bottomBar(
                    document.pages.any((p) => !_deleting.contains(p.id)),
                    document.status,
                  ),
                ),
              ),
      ),
    );
  }

  /// Header, pages and tools; at large text the header and tools scroll with the pages.
  Widget _workspace(ScanDocument document) {
    final pages = [
      for (final p in document.pages)
        if (!_deleting.contains(p.id)) p,
    ];
    final selected = pageOf(document, _selectedId);
    final large = isLargeText(context);
    final header = WorkspaceHeader(
      document: document,
      pageCount: pages.length,
      onBack: () => _leaveFor(widget.onBack),
      onRename: () => _rename(document),
    );
    final tools = KeyedSubtree(
      key: _toolsKey,
      child: _padded(
        selected == null
            ? _hint('Tap a page to filter, turn, retake or delete it.')
            : _tools(selected, pages.indexOf(selected) + 1),
      ),
    );
    return Column(
      children: [
        if (!large || pages.isEmpty) header,
        if (pages.isEmpty)
          Expanded(child: EmptyWorkspace(onAdd: _addPage))
        else ...[
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  if (large) header,
                  _padded(
                    PageGrid(
                      pages: pages,
                      selectedId: selected?.id,
                      previews: _previews,
                      onTap: _select,
                      onMove: (id, before) => _apply(moveBefore(id, before)),
                      onAdd: _addPage,
                    ),
                  ),
                  _padded(
                    _hint(
                      'Hold and drag to reorder. '
                      'A new page lands after the selected one.',
                    ),
                  ),
                  if (large) tools,
                ],
              ),
            ),
          ),
          if (!large) tools,
        ],
      ],
    );
  }

  static Widget _padded(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
    child: child,
  );

  Widget _tools(DocPage page, int number) => PageTools(
    page: page,
    onFilter: (f) => _apply(onPage(page.id, (d) => d.setFilter(page.id, f))),
    onCorners: () => _leaveFor(() => widget.onRedoCorners(page.id)),
    onRetake: () => _leaveFor(() => widget.onRetake(page.id)),
    onTurnLeft: () => _apply(onPage(page.id, (d) => d.rotatePageLeft(page.id))),
    onTurnRight: () =>
        _apply(onPage(page.id, (d) => d.rotatePageRight(page.id))),
    onDelete: () => _delete(page, number),
  );

  /// Finish beside Review and export, stacked when the bar is too narrow for the text size.
  Widget _bottomBar(bool hasPages, DocumentStatus status) {
    final review = PrimaryButton(
      label: 'Review and export',
      trailingIcon: Icons.arrow_forward,
      onPressed: hasPages ? () => _leaveFor(widget.onReviewExport) : null,
    );
    final finish = status == DocumentStatus.draft
        ? TintButton(label: 'Finish', onPressed: hasPages ? _finish : null)
        : null;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.s16),
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          if (finish == null || box.maxWidth / scale >= _barOneRowWidth) {
            return Row(
              spacing: AppSpace.s12,
              children: [
                ?finish,
                Expanded(child: review),
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s12,
            children: [finish, review],
          );
        },
      ),
    );
  }

  Widget _hint(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.s8,
      AppSpace.s16,
      AppSpace.s8,
      AppSpace.s16,
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: AppType.caption.copyWith(color: AppColors.inkMuted),
    ),
  );
}
