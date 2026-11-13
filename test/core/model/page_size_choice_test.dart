import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';

void main() {
  test('every choice survives a JSON round-trip', () {
    final choices = [
      const AutoPageSize(),
      const FixedPageSize(A4()),
      const FixedPageSize(Letter()),
      FixedPageSize(CustomPageSize(100, 148.5)),
    ];
    for (final choice in choices) {
      final json = jsonDecode(jsonEncode(choice.toJson()));
      expect(PageSizeChoice.fromJson(json as Map<String, Object?>), choice);
    }
  });

  test('fromJson rejects an unknown kind', () {
    expect(
      () => PageSizeChoice.fromJson(const {'kind': 'legal'}),
      throwsFormatException,
    );
  });

  test('choices have value equality', () {
    expect(const FixedPageSize(A4()), isNot(const FixedPageSize(Letter())));
    expect(const AutoPageSize(), isNot(const FixedPageSize(A4())));
  });
}
