/// Where the next scanned page goes.
sealed class PageSlot {
  const PageSlot();
}

/// A new document, created when its first page is saved.
final class NewDocument extends PageSlot {
  const NewDocument();
}

/// After page [index] of [documentId]; -1 means first.
final class AfterPage extends PageSlot {
  const AfterPage(this.documentId, this.index);

  final String documentId;
  final int index;
}

/// In place of page [pageId] of [documentId], for a retake or redone corners.
final class InPlaceOf extends PageSlot {
  const InPlaceOf(this.documentId, this.pageId);

  final String documentId;
  final String pageId;
}

/// A photo to make a page from; an [owned] photo is a temp file the app moves into the store or deletes.
typedef Photo = ({String path, bool owned});
