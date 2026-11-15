import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/testing/fakes.dart';

import 'fit.dart';
import 'library_host.dart';

/// A pruned walk of widths 320-480, heights 568-960, the four bar pairs and text scales 1.0-2.0.
const phones = <Phone>[
  (width: 320, height: 568, top: 48, bottom: 48, scale: 1.0),
  (width: 320, height: 568, top: 48, bottom: 48, scale: 2.0),
  (width: 320, height: 568, top: 24, bottom: 48, scale: 1.5),
  (width: 360, height: 640, top: 24, bottom: 48, scale: 1.3),
  (width: 360, height: 640, top: 48, bottom: 24, scale: 2.0),
  (width: 393, height: 780, top: 48, bottom: 24, scale: 1.15),
  (width: 412, height: 915, top: 48, bottom: 48, scale: 1.0),
  (width: 430, height: 844, top: 0, bottom: 0, scale: 1.75),
  (width: 480, height: 960, top: 0, bottom: 0, scale: 2.0),
  (width: 480, height: 568, top: 48, bottom: 24, scale: 2.0),
  (width: 320, height: 960, top: 24, bottom: 48, scale: 1.0),
];

const names = [
  'Car insurance',
  'Lecture notes',
  'Pharmacy receipt',
  'Taxes',
  'Passport',
  'Rent contract',
  'Warranty',
  'Bank letter',
  'School report',
  'Recipe',
  'Invoice 2041',
  'Payslip',
];

/// Sixty characters in words, and sixty without a space.
final long = ('Quarterly tax statement ' * 3).substring(0, 60);
final unbroken = ('Quarterlytaxstatement' * 3).substring(0, 60);

/// A store that can hang or fail its listing, and refuse to delete.
class Faulty extends InMemoryDocumentStore {
  Future<List<ScanDocument>> Function()? listing;
  var refusesDelete = false;

  @override
  Future<List<ScanDocument>> list() => listing?.call() ?? super.list();

  @override
  Future<void> delete(String id) async {
    if (refusesDelete) throw const FileSystemException('read-only', '/docs');
    return super.delete(id);
  }
}

/// A store of the first [count] of [names], the latest a draft when there are several.
Future<InMemoryDocumentStore> shelfOf(int count, {int unreadable = 0}) async {
  final shelf = Shelf();
  for (var i = count - 1; i >= 0; i--) {
    await shelf.seed(
      names[i],
      pages: i + 1,
      daysAgo: i * i * 3,
      finished: i > 0 || count == 1,
    );
  }
  return shelf.store..unreadable = unreadable;
}

/// A store whose names run to sixty characters, the latest a [draft].
Future<InMemoryDocumentStore> longShelf({bool draft = true}) async {
  final shelf = Shelf();
  await shelf.seed('$long again', pages: 12, daysAgo: 400);
  await shelf.seed(unbroken, pages: 3, daysAgo: 2);
  if (draft) await shelf.seed(long, pages: 5, finished: false);
  return shelf.store;
}

Future<void> search(WidgetTester tester, String? query) async {
  await tester.showKeyboard(find.byType(TextField));
  if (query != null) await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
}

/// Opens the rename and delete sheet for the document called [name] and, when given, picks [choice].
Future<void> actions(WidgetTester tester, String name, [String? choice]) async {
  await tester.scrollUntilVisible(
    find.text(name),
    60,
    scrollable: resultsList.first,
  );
  await tester.pump();
  await tester.longPress(find.text(name));
  await tester.pumpAndSettle();
  if (choice == null) return;
  await tester.tap(find.text(choice));
  await tester.pumpAndSettle();
}

final sheet = find.byType(BottomSheet);
final dialog = find.byType(AlertDialog);

/// Each library state: how to reach it on a phone, returning the sheet or dialog it shows, if any.
final states = <String, Future<Finder?> Function(WidgetTester, Phone)>{
  'loading': (tester, phone) async {
    final store = Faulty()
      ..listing = () => Completer<List<ScanDocument>>().future;
    await pumpOnPhone(tester, phone, store, settle: false);
    return null;
  },
  'a failed load': (tester, phone) async {
    final store = Faulty()
      ..listing = () async =>
          throw const FileSystemException('unreadable', '/docs');
    await pumpOnPhone(tester, phone, store);
    return null;
  },
  'the empty library with an unreadable scan': (tester, phone) async {
    await pumpOnPhone(tester, phone, await shelfOf(0, unreadable: 1));
    return null;
  },
  for (final count in [1, 2, 12])
    '$count documents': (tester, phone) async {
      await pumpOnPhone(tester, phone, await shelfOf(count));
      return null;
    },
  '12 documents and unreadable scans': (tester, phone) async {
    await pumpOnPhone(tester, phone, await shelfOf(12, unreadable: 3));
    return null;
  },
  'long names': (tester, phone) async {
    await pumpOnPhone(tester, phone, await longShelf());
    return null;
  },
  for (final (label, query) in [('with results', 're'), ('without', 'zzz')])
    'a search $label': (tester, phone) async {
      await pumpOnPhone(tester, phone, await shelfOf(12));
      await search(tester, query);
      return null;
    },
  for (final (label, query) in [
    ('an empty search', null),
    ('a search with results', 're'),
    ('a search without', 'zzz'),
  ])
    'the keyboard over $label': (tester, phone) async {
      await pumpOnPhone(tester, phone, await shelfOf(12));
      await search(tester, query);
      await raiseKeyboard(tester, phone);
      return null;
    },
  'the keyboard over a search of long names': (tester, phone) async {
    await pumpOnPhone(tester, phone, await longShelf());
    await search(tester, 'quarter');
    await raiseKeyboard(tester, phone);
    return null;
  },
  'the actions sheet': (tester, phone) async {
    await pumpOnPhone(tester, phone, await longShelf(draft: false));
    await actions(tester, unbroken);
    return sheet;
  },
  'the rename dialog': (tester, phone) async {
    await pumpOnPhone(tester, phone, await longShelf(draft: false));
    await actions(tester, unbroken, 'Rename');
    return dialog;
  },
  'the keyboard over the rename dialog': (tester, phone) async {
    await pumpOnPhone(tester, phone, await shelfOf(1));
    await actions(tester, names.first, 'Rename');
    await raiseKeyboard(tester, phone);
    return dialog;
  },
  'the keyboard over a refused empty name': (tester, phone) async {
    await pumpOnPhone(tester, phone, await shelfOf(1));
    await actions(tester, names.first, 'Rename');
    await raiseKeyboard(tester, phone);
    await tester.enterText(find.byType(TextField).last, ' ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Enter a name'), findsOneWidget);
    return dialog;
  },
  'the delete dialog': (tester, phone) async {
    await pumpOnPhone(tester, phone, await longShelf(draft: false));
    await actions(tester, unbroken, 'Delete');
    return dialog;
  },
  'a refused delete': (tester, phone) async {
    final store = Faulty()..refusesDelete = true;
    await store.save(await store.create(name: names.first));
    await pumpOnPhone(tester, phone, store);
    await actions(tester, names.first, 'Delete');
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    return find.byType(SnackBar);
  },
};

void main() {
  for (final phone in phones) {
    final (:width, :height, :top, :bottom, :scale) = phone;
    group('on $width x $height, bars $top/$bottom, text scale $scale', () {
      for (final MapEntry(key: state, value: arrive) in states.entries) {
        testWidgets('$state fits', (tester) async {
          final within = await arrive(tester, phone);
          await expectFits(
            tester,
            phone,
            within: within,
            names: {long, unbroken, if (within != null) ...names},
          );
        });
      }
    });
  }
}
