// Cuts the API's full description down to what the customer app calls, and
// writes it to openapi.json, from which the Dart client is generated.
//
//   dart run tool/customer_spec.dart <path to the API's full openapi.json>
//
// Staff screens are the web dashboard, and the sync agent and scheduler are
// separate programs, so their calls and models stay out of the app.
import 'dart:convert';
import 'dart:io';

const _exact = ['/v1/app-errors', '/v1/me'];
const _under = [
  '/v1/me/addresses',
  '/v1/me/devices',
  '/v1/orders',
  '/v1/stores'
];

bool _wanted(String path) =>
    _exact.contains(path) ||
    _under.any((root) => path == root || path.startsWith('$root/'));

void _refs(Object? node, Set<String> into) {
  if (node is Map) {
    final ref = node[r'$ref'];
    if (ref is String) into.add(ref.split('/').last);
    for (final v in node.values) {
      _refs(v, into);
    }
  } else if (node is List) {
    for (final v in node) {
      _refs(v, into);
    }
  }
}

void main(List<String> args) {
  if (args.length != 1) {
    stderr
        .writeln('usage: dart run tool/customer_spec.dart <full openapi.json>');
    exit(64);
  }
  final spec =
      jsonDecode(File(args.single).readAsStringSync()) as Map<String, dynamic>;
  final paths = (spec['paths'] as Map<String, dynamic>)
    ..removeWhere((path, _) => !_wanted(path));

  // Keep only the models those calls reach, directly or through other models.
  final all = (spec['components'] as Map<String, dynamic>)['schemas']
      as Map<String, dynamic>;
  final used = <String>{};
  _refs(paths, used);
  final queue = [...used];
  while (queue.isNotEmpty) {
    final more = <String>{};
    _refs(all[queue.removeLast()], more);
    for (final name in more) {
      if (used.add(name)) queue.add(name);
    }
  }
  all.removeWhere((name, _) => !used.contains(name));

  File('openapi.json').writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(spec)}\n');
  stdout.writeln('openapi.json: ${paths.length} paths, ${all.length} models');
}
