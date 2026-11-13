import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/testing/fakes.dart';

final now = DateTime(2026, 11, 13, 9);

/// An in-memory store whose save times are set per document by [seed].
class Shelf {
  var time = now;
  late final store = InMemoryDocumentStore(clock: () => time);

  /// Saves a document named [name] with [pages] pages, last updated [daysAgo] days before [now].
  Future<ScanDocument> seed(
    String name, {
    int pages = 1,
    int daysAgo = 0,
    bool finished = true,
    String flatPath = '/missing/flat.png',
  }) async {
    time = now.subtract(Duration(days: daysAgo, minutes: 1));
    var doc = await store.create(name: name);
    for (var i = 0; i < pages; i++) {
      doc = doc.insertPageAfter(i - 1, pageAt(flatPath, id: '${doc.id}-$i'));
    }
    if (finished) doc = doc.finish();
    return store.save(doc);
  }
}

DocPage pageAt(String flatPath, {String id = 'p'}) => DocPage(
  id: id,
  originalPath: null,
  flatPath: flatPath,
  outline: PageOutline(Corners.inset()),
);
