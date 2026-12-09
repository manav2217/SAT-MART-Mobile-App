import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The apps reach data only through the API. Supabase is used for signing in
/// and nothing else: no tables, storage or edge functions from a phone.
void main() {
  test('no code talks to Supabase tables, storage or functions', () {
    final roots =
        [Directory('lib'), Directory('../../lib')].where((d) => d.existsSync());
    final banned = RegExp(
        r'\b(supa|client|Supabase\.instance\.client)\s*\.\s*(from|storage|functions|rpc|channel)\b');
    final found = <String>[];
    for (final root in roots) {
      for (final f in root.listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') || f.path.contains('/gen/')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (banned.hasMatch(lines[i])) found.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(found, isEmpty);
  });
}
