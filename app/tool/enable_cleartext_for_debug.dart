// Lets the DEBUG Android build talk to your local server over http://
// (Android blocks plain http by default). Release builds are not touched.
//
// Run once, after `flutter create .`:
//   dart run tool/enable_cleartext_for_debug.dart
import 'dart:io';

void main() {
  final file = File('android/app/src/debug/AndroidManifest.xml');

  if (!file.existsSync()) {
    stderr.writeln('Not found: ${file.path}. Run `flutter create .` inside app/ first.');
    exit(1);
  }

  final xml = file.readAsStringSync();

  if (xml.contains('usesCleartextTraffic')) {
    stdout.writeln('Already enabled. Nothing to do.');
    return;
  }

  final String updated;
  if (xml.contains('<application')) {
    updated = xml.replaceFirst('<application', '<application android:usesCleartextTraffic="true"');
  } else {
    updated = xml.replaceFirst(
      '</manifest>',
      '    <application android:usesCleartextTraffic="true" />\n</manifest>',
    );
  }

  file.writeAsStringSync(updated);
  stdout.writeln('Done: debug build may use http:// for the local server.');
}
