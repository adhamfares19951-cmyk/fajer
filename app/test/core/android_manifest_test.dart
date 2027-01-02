import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a release build may reach the server', () {
    // Release builds read the main manifest only, never the debug or profile one.
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest,
      contains('<uses-permission android:name="android.permission.INTERNET"/>'),
    );
  });
}
