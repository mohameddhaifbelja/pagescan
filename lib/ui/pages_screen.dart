import 'package:flutter/material.dart';

import '../core/model/scan_filter.dart';
import '../session/scan_session.dart';

/// The document's pages, with a button to scan another.
class PagesScreen extends StatelessWidget {
  const PagesScreen({super.key, required this.session, required this.onScan});

  final ScanSession session;

  /// Starts a capture; null disables the scan button.
  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('pagescan')),
      body: ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.pages.isEmpty
            ? const _EmptyState()
            : ListView.builder(
                itemCount: session.pages.length,
                itemBuilder: (context, i) => ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text('Page ${i + 1}'),
                  subtitle: Text(_filterLabel(session.pages[i].filter)),
                ),
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: onScan,
        icon: const Icon(Icons.document_scanner_outlined),
        label: const Text('Scan'),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.document_scanner_outlined,
            size: 64,
            color: theme.hintColor,
          ),
          const SizedBox(height: 16),
          Text('No pages yet', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Tap Scan to capture a page.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

String _filterLabel(ScanFilter filter) => switch (filter) {
  ScanFilter.color => 'Color',
  ScanFilter.grayscale => 'Grayscale',
  ScanFilter.blackWhite => 'Black & white',
};
