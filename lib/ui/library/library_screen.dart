import 'dart:async';
import 'dart:developer';

import 'package:flutter/material.dart';

import '../../core/document_store.dart';
import '../../core/model/scan_document.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../workspace/preview_cache.dart';
import 'arrange.dart';
import 'document_actions.dart';
import 'document_tiles.dart';
import 'empty_library.dart';
import 'library_bottom_bar.dart';
import 'library_header.dart';

/// The home screen: saved documents, the latest draft to continue, search, and the scan and import actions.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.store,
    required this.onScan,
    required this.onImport,
    required this.onOpenDocument,
    this.onSettings,
    this.clock = DateTime.now,
    this.previews,
  });

  final DocumentStore store;
  final VoidCallback onScan;
  final VoidCallback onImport;
  final ValueChanged<String> onOpenDocument;

  /// Shows the settings button when set.
  final VoidCallback? onSettings;

  /// Today's date for the relative dates under each document.
  final DateTime Function() clock;

  /// Renders each first page with its filter and turns when set; its directory must be a cache directory.
  final PreviewCache? previews;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

sealed class _Shelf {}

final class _Loading extends _Shelf {}

final class _Failed extends _Shelf {}

final class _Loaded extends _Shelf {
  _Loaded(this.documents, this.unreadable);

  final List<ScanDocument> documents;
  final int unreadable;
}

class _LibraryScreenState extends State<LibraryScreen> {
  _Shelf _shelf = _Loading();
  late final StreamSubscription<void> _changes;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// Counts loads so a slow one never overwrites a newer result.
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    _changes = widget.store.changes.listen((_) => _load());
    _search.addListener(() => setState(() {}));
    _searchFocus.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _changes.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _Shelf next;
    try {
      final library = await widget.store.load();
      next = _Loaded(library.documents, library.unreadable);
    } on Exception catch (error, stack) {
      log(
        'listing documents failed',
        name: 'library',
        error: error,
        stackTrace: stack,
      );
      next = _Failed();
    }
    if (!mounted || generation != _generation) return;
    if (next case _Loaded(documents: [])) _search.clear();
    setState(() => _shelf = next);
  }

  void _retry() {
    setState(() => _shelf = _Loading());
    _load();
  }

  /// Drops search focus before [go] covers the screen, so the returning route does not restore it.
  void _leave(VoidCallback go) {
    _searchFocus.unfocus();
    go();
  }

  void _scan() => _leave(widget.onScan);

  void _import() => _leave(widget.onImport);

  void _open(ScanDocument document) =>
      _leave(() => widget.onOpenDocument(document.id));

  void _actions(ScanDocument document) =>
      _leave(() => showDocumentActions(context, widget.store, document));

  @override
  Widget build(BuildContext context) {
    final shelf = _shelf;
    final settings = widget.onSettings;
    final empty = shelf is _Loaded && shelf.documents.isEmpty;
    final searchShown = shelf is _Loaded && !empty;
    final typing =
        _searchFocus.hasFocus && MediaQuery.viewInsetsOf(context).bottom > 0;
    final header = LibraryHeader(
      typing: typing,
      onSettings: empty || settings == null ? null : () => _leave(settings),
      search: searchShown
          ? LibrarySearchField(controller: _search, focusNode: _searchFocus)
          : null,
    );
    return PopScope(
      canPop: !searchShown || (_search.text.isEmpty && !_searchFocus.hasFocus),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _search.clear();
        _searchFocus.unfocus();
      },
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!searchShown) header,
              if (shelf case _Loaded(:final unreadable) when unreadable > 0)
                _UnreadableNote(count: unreadable),
              Expanded(
                child: switch (shelf) {
                  _Loading() => const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.accent,
                      semanticsLabel: 'Loading your scans',
                    ),
                  ),
                  _Failed() => _LoadFailed(onRetry: _retry),
                  _Loaded(documents: []) => EmptyLibrary(
                    onScan: _scan,
                    onImport: _import,
                  ),
                  _Loaded(:final documents) => _results(documents, header),
                },
              ),
              if (shelf is _Loaded && !empty && !typing)
                LibraryBottomBar(onScan: _scan, onImport: _import),
            ],
          ),
        ),
      ),
    );
  }

  /// The results, under a [header] that scrolls away with them.
  Widget _results(List<ScanDocument> documents, Widget header) {
    final query = _search.text.trim();
    final (:draft, :listed) = arrange(
      documents,
      query: query,
      searching: _searchFocus.hasFocus,
    );
    final now = widget.clock();
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(child: header),
        if (draft != null)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.s24,
              AppSpace.s24,
              AppSpace.s24,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: ContinueCard(
                document: draft,
                now: now,
                onOpen: _open,
                onActions: _actions,
                previews: widget.previews,
              ),
            ),
          ),
        if (listed.isNotEmpty || query.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.s24,
              draft == null ? AppSpace.s24 : AppSpace.s32,
              AppSpace.s24,
              AppSpace.s16,
            ),
            sliver: SliverToBoxAdapter(
              child: SectionHeader(
                title: query.isEmpty ? 'Recent' : 'Results',
                count: listed.length,
              ),
            ),
          ),
        if (listed.isEmpty && query.isNotEmpty)
          SliverToBoxAdapter(child: _NoMatches(query: query)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.s24,
            0,
            AppSpace.s24,
            AppSpace.s16,
          ),
          sliver: DocumentGrid(
            documents: listed,
            now: now,
            onOpen: _open,
            onActions: _actions,
            previews: widget.previews,
          ),
        ),
      ],
    );
  }
}

class _UnreadableNote extends StatelessWidget {
  const _UnreadableNote({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s24,
        AppSpace.s8,
        AppSpace.s24,
        0,
      ),
      child: Text(
        count == 1
            ? "1 scan couldn't be read"
            : "$count scans couldn't be read",
        style: AppType.bodySmall.copyWith(color: AppColors.inkMuted),
      ),
    );
  }
}

class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpace.s24),
      child: Text(
        'No documents match “$query”',
        textAlign: TextAlign.center,
        style: AppType.body.copyWith(color: AppColors.inkMuted),
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpace.s16,
          children: [
            Text(
              "Couldn't load your scans",
              textAlign: TextAlign.center,
              style: AppType.title.copyWith(color: AppColors.ink),
            ),
            Text(
              'Something went wrong reading your documents from this phone.',
              textAlign: TextAlign.center,
              style: AppType.bodySmall.copyWith(color: AppColors.inkMuted),
            ),
            TintButton(
              label: 'Try again',
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}
