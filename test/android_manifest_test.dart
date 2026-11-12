import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest = File(
    'android/app/src/main/AndroidManifest.xml',
  ).readAsStringSync();

  test('release manifest declares no INTERNET permission', () {
    expect(manifest, isNot(contains('android.permission.INTERNET')));
  });

  test('the activity is locked to portrait', () {
    expect(manifest, contains('android:screenOrientation="portrait"'));
  });
}
