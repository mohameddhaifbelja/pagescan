import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/document_store.dart';
import '../../core/model/doc_page.dart';
import '../../core/model/scan_document.dart';
import '../../core/model/scan_filter.dart';
import '../../core/page_flattener.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import 'document_edits.dart';
import 'empty_workspace.dart';
import 'page_grid.dart';
import 'page_list.dart';
import 'page_tools.dart';
import 'preview_cache.dart';
import 'style_picker.dart';
import 'workspace_dialogs.dart';
import 'workspace_header.dart';
import 'zoom_view.dart';

/// One document's style, and its pages, one below the other, to select, turn, retake, reorder and delete, saved after every change.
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

  /// A page with a new flat image (added, retaken, corners redone) to scroll to once this screen is on top.
  String? _revealId;

  /// Whether the pages show as the grid to drag into a new order.
  var _reordering = false;
  Future<void> _saves = Future.value();
  var _pendingSaves = 0;
  var _left = false;
  var _leaving = false;

  /// Messages whose snack bar has not closed, to show again when leaving clears the snack bars.
  final _unclosed = <Object, String>{};
  var _reloadTicket = 0;

  /// Pages deleted on screen whose undo window is still open; the store keeps them, and their files, until it closes.
  final _deleting = <String>{};
  BuildContext? _undoContext;
  double _undoHeight = 0;

  /// Pages drawn so far with the style just picked; null when none are being drawn.
  StyleProgress? _styleProgress;
  var _styleTicket = 0;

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
    final shown = {for (final p in _document?.pages ?? <DocPage>[]) p.flatPath};
    final fresh = _document == null
        ? null
        : document.pages.where((p) => !shown.contains(p.flatPath)).firstOrNull;
    setState(() {
      _document = document;
      if (fresh != null) {
        _revealId = fresh.id;
        _selectedId = fresh.id;
      }
    });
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
            content: Builder(
              builder: (context) {
                _undoContext = context;
                return Text('Page $number deleted');
              },
            ),
            persist: false,
            action: undo,
          ),
        )
        .closed
        .then((reason) {
          if (reason != SnackBarClosedReason.action) _remove(page.id);
        });
    _measureUndo();
  }

  RenderBox? _undoBox() {
    final context = _undoContext;
    if (context == null || !context.mounted) return null;
    RenderBox? box;
    context.visitAncestorElements((element) {
      if (element.widget is! SnackBar) return true;
      box = element.renderObject as RenderBox?;
      return false;
    });
    return box;
  }

  /// Follows the height of the undo message as it slides in, so the list can end above it.
  void _measureUndo([double? last]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _deleting.isEmpty) return;
      final height = _undoBox()?.size.height ?? 0;
      if (height != _undoHeight) setState(() => _undoHeight = height);
      if (height == 0 || height != last) {
        WidgetsBinding.instance.scheduleFrame();
        _measureUndo(height);
      }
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

  /// Selects page [pageId], or unselects it when it is selected.
  void _select(String pageId) =>
      setState(() => _selectedId = _selectedId == pageId ? null : pageId);

  /// Scans a new page in after page [pageId], or at the end when null, once removals are saved.
  Future<void> _addAfter(String? pageId) => _leaveFor(() {
    final pages = _document!.pages;
    widget.onAddPage(
      pageId == null
          ? pages.length - 1
          : pages.indexWhere((p) => p.id == pageId),
    );
  });

  Future<void> _pickStyle(ScanDocument document) async {
    final style = await showStylePicker(context, document.filter);
    if (style == null || !mounted) return;
    if (!await _apply((d) => d.setFilter(style)) || !mounted) return;
    await _drawAll(style);
  }

  /// Draws every shown page with [style], counting as it goes, unless a newer pick takes over; the stored document has every page in [style] already.
  Future<void> _drawAll(ScanFilter style) async {
    final ticket = ++_styleTicket;
    final pages = [
      for (final p in _document!.pages)
        if (!_deleting.contains(p.id)) p,
    ];
    var failed = 0;
    for (var i = 0; i < pages.length; i++) {
      setState(() => _styleProgress = (done: i, total: pages.length));
      final drawn = await Future.sync(
        () => _previews.render(pages[i]),
      ).then((_) => true, onError: (Object _) => false);
      if (!mounted || ticket != _styleTicket) return;
      if (!drawn) failed++;
    }
    setState(() => _styleProgress = null);
    if (failed > 0) {
      _tell(
        'Could not show ${counted(failed, 'page')} with ${styleName(style)}.',
      );
    }
  }

  Future<void> _rename(ScanDocument document) async {
    final name = await showRenameDialog(context, document.name);
    if (name == null || name == document.name || !mounted) return;
    await _apply((d) => d.rename(name));
  }

  @override
  Widget build(BuildContext context) {
    final document = _document;
    return PopScope(
      canPop: _deleting.isEmpty && !_leaving && !_reordering,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _reordering
            ? setState(() => _reordering = false)
            : _leaveFor(widget.onBack);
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ?_pinned(document),
                      _bottomBar(
                        document.pages.any((p) => !_deleting.contains(p.id)),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  List<DocPage> _shown(ScanDocument document) => [
    for (final p in document.pages)
      if (!_deleting.contains(p.id)) p,
  ];

  /// The tools for the selected page, or the way to reorder, above the bottom bar so the undo message sits over neither.
  Widget? _pinned(ScanDocument document) {
    final pages = _shown(document);
    if (pages.isEmpty) return null;
    if (_reordering) {
      return _strip(
        'Hold and drag a page to move it.',
        TintButton(
          label: 'Done',
          onPressed: () => setState(() => _reordering = false),
        ),
      );
    }
    final selected = pageOf(document, _selectedId);
    if (selected != null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpace.s8),
        child: _padded(_tools(selected, pages.indexOf(selected) + 1)),
      );
    }
    return _strip(
      'Tap a page to edit it.',
      pages.length < 2
          ? null
          : TintButton(
              label: 'Reorder',
              icon: Icons.swap_vert,
              onPressed: () => setState(() => _reordering = true),
            ),
    );
  }

  /// The header and pages, or the reorder grid.
  Widget _workspace(ScanDocument document) {
    final pages = _shown(document);
    final selected = pageOf(document, _selectedId);
    final header = WorkspaceHeader(
      document: document,
      pageCount: pages.length,
      onBack: () => _leaveFor(widget.onBack),
      onRename: () => _rename(document),
      onStyle: () => _pickStyle(document),
      styleProgress: _styleProgress,
    );
    if (pages.isEmpty) {
      return Column(
        children: [
          header,
          Expanded(child: EmptyWorkspace(onAdd: () => _addAfter(null))),
        ],
      );
    }
    if (_reordering) {
      return SingleChildScrollView(
        child: Column(
          children: [
            header,
            _padded(
              PageGrid(
                pages: pages,
                previews: _previews,
                onMove: (id, before) => _apply(moveBefore(id, before)),
              ),
            ),
          ],
        ),
      );
    }
    return PageList(
      header: header,
      pages: pages,
      selectedId: selected?.id,
      previews: _previews,
      onTap: _select,
      onTapOutside: () => setState(() => _selectedId = null),
      onDoubleTap: (id) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              ZoomView(page: pageOf(document, id)!, previews: _previews),
        ),
      ),
      bottomInset: _deleting.isEmpty ? 0 : _undoHeight,
      revealId: _revealId,
      onRevealed: () => setState(() => _revealId = null),
      footer: TintButton(
        label: 'Add page',
        icon: Icons.add,
        onPressed: () => _addAfter(null),
      ),
    );
  }

  /// A hint, with [action] beside it or under it when it does not fit, pinned under the pages.
  Widget _strip(String hint, Widget? action) => _padded(
    Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpace.s12,
      runSpacing: AppSpace.s8,
      children: [_hint(hint), ?action],
    ),
  );

  static Widget _padded(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
    child: child,
  );

  Widget _tools(DocPage page, int number) => PageTools(
    page: page,
    onCorners: () => _leaveFor(() => widget.onRedoCorners(page.id)),
    onRetake: () => _leaveFor(() => widget.onRetake(page.id)),
    onTurnLeft: () => _apply(onPage(page.id, (d) => d.rotatePageLeft(page.id))),
    onTurnRight: () =>
        _apply(onPage(page.id, (d) => d.rotatePageRight(page.id))),
    onAddAfter: () => _addAfter(page.id),
    onDelete: () => _delete(page, number),
  );

  Widget _bottomBar(bool hasPages) => Padding(
    padding: const EdgeInsets.all(AppSpace.s16),
    child: PrimaryButton(
      label: 'Review and export',
      trailingIcon: Icons.arrow_forward,
      onPressed: hasPages ? () => _leaveFor(widget.onReviewExport) : null,
    ),
  );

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
