import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../core/model/page_size.dart';
import '../core/model/scan_page.dart';

/// The pages being assembled into one document, and the page size they export at.
class ScanSession extends ChangeNotifier {
  final List<ScanPage> _pages = [];
  PageSize _pageSize = const A4();

  List<ScanPage> get pages => UnmodifiableListView(_pages);
  PageSize get pageSize => _pageSize;

  void add(ScanPage page) {
    if (_pages.any((p) => p.id == page.id)) {
      throw ArgumentError.value(page.id, 'page.id', 'already in session');
    }
    _pages.add(page);
    notifyListeners();
  }

  /// Replaces the page with the same id.
  void update(ScanPage page) {
    _pages[_indexOf(page.id)] = page;
    notifyListeners();
  }

  void remove(String id) {
    _pages.removeAt(_indexOf(id));
    notifyListeners();
  }

  /// Moves the page at [fromIndex] so it ends up at [toIndex].
  void move(int fromIndex, int toIndex) {
    RangeError.checkValidIndex(fromIndex, _pages, 'fromIndex');
    RangeError.checkValidIndex(toIndex, _pages, 'toIndex');
    _pages.insert(toIndex, _pages.removeAt(fromIndex));
    notifyListeners();
  }

  void setPageSize(PageSize size) {
    if (size == _pageSize) return;
    _pageSize = size;
    notifyListeners();
  }

  void clear() {
    _pages.clear();
    notifyListeners();
  }

  int _indexOf(String id) {
    final index = _pages.indexWhere((p) => p.id == id);
    if (index < 0) throw ArgumentError.value(id, 'id', 'no such page');
    return index;
  }
}
