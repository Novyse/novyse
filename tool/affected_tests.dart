// Selects the test files affected by the changes on this branch.
//
// Builds the import/export/part graph of `lib/` and `test/`, then keeps every
// `*_test.dart` file that reaches a changed file through that graph, directly
// or transitively (barrel files and `part` files included).
//
// Files that can invalidate every test (dependencies, l10n config, assets) make
// the tool fall back to the full suite.
//
// Usage:
//   dart run tool/affected_tests.dart [--base <ref>] [--all] [--list] [--run]
//                                     [--coverage] [--verbose]
//
// Exit codes: 0 when the selection (or the test run) succeeds, the test exit
// code when tests fail, 64 on a usage error.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

const _packageName = 'novyse';

/// Changes to these files can affect anything, so the full suite is required.
const _fullSuiteFiles = {
  'pubspec.yaml',
  'pubspec.lock',
  'analysis_options.yaml',
  'dart_test.yaml',
  'l10n.yaml',
};

final _directivePattern = RegExp(r'''^\s*(import|export|part)\b\s*(.*)$''');
final _uriPattern = RegExp(r'''['"]([^'"]+)['"]''');

void main(List<String> argv) {
  runZonedGuarded(() => _run(argv), (error, stack) {
    // A closed downstream pipe (e.g. `--list | head`) is not a failure.
    if (error is FileSystemException && error.osError?.errorCode == 32) {
      return;
    }
    stderr.writeln('$error');
    stderr.writeln(stack);
    exitCode = 1;
  });
}

Future<void> _run(List<String> argv) async {
  final options = _Options.parse(argv);
  if (options.help) {
    _printUsage();
    return;
  }

  final graph = _TestGraph.scan();

  if (options.all) {
    if (!options.list) {
      _printHeader(
        base: null,
        changed: const [],
        selected: graph.tests,
        total: graph.tests.length,
        reason: 'forced with --all',
      );
    }
    await _finish(graph.tests, options);
    return;
  }

  final base = _resolveBase(options.base);
  if (base == null) {
    _warn(
      options.base == null
          ? 'no usable git base ref, running the full suite'
          : 'base ref "${options.base}" cannot be resolved, running the full suite',
    );
    if (!options.list) {
      _printHeader(
        base: null,
        changed: const [],
        selected: graph.tests,
        total: graph.tests.length,
        reason: 'unknown base ref',
      );
    }
    await _finish(graph.tests, options);
    return;
  }

  final changed = _changedFiles(base);
  if (changed.isEmpty) {
    stdout.writeln('No changes against $base, nothing to test.');
    return;
  }

  final triggers = changed.where(_needsFullSuite).toList()..sort();
  final selected = triggers.isEmpty
      ? graph.affectedTests(changed)
      : graph.tests;

  if (!options.list) {
    _printHeader(
      base: base,
      changed: changed,
      selected: selected,
      total: graph.tests.length,
      reason: triggers.isEmpty
          ? null
          : 'full suite required by ${triggers.join(', ')}',
      verbose: options.verbose,
    );

    if (selected.isEmpty) {
      _reportUntested(changed, graph);
    }
  }

  await _finish(selected, options);
}

Future<void> _finish(List<String> selected, _Options options) async {
  if (options.list) {
    try {
      selected.forEach(stdout.writeln);
    } on FileSystemException {
      // The downstream pipe closed (e.g. `| head`); nothing left to print.
    }
    return;
  }
  if (!options.run) {
    stdout.writeln('');
    stdout.writeln(
      'Run them with `flutter test <file...>`, '
      'or let this tool do it with --run.',
    );
    return;
  }
  if (selected.isEmpty) {
    stdout.writeln('No affected tests to run.');
    return;
  }

  final executable = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final process = await Process.start(
    executable,
    ['test', if (options.coverage) '--coverage', ...selected],
    mode: ProcessStartMode.inheritStdio,
    runInShell: Platform.isWindows,
  );
  final code = await process.exitCode;
  if (code != 0) {
    exit(code);
  }
}

/// Prints the changed lib files that no test can reach, so an empty selection
/// is visible instead of silent.
void _reportUntested(List<String> changed, _TestGraph graph) {
  final reachable = graph.reachableFromTests();
  final untested =
      changed
          .map(_normalize)
          .where((path) => path.startsWith('lib/') && !reachable.contains(path))
          .toList()
        ..sort();
  if (untested.isEmpty) {
    stdout.writeln(
      'No test imports the changed files, so there is nothing to run.',
    );
    return;
  }
  stdout.writeln('No test imports these changed files:');
  for (final path in untested) {
    stdout.writeln('  $path');
  }
}

void _printHeader({
  required String? base,
  required List<String> changed,
  required List<String> selected,
  required int total,
  String? reason,
  bool verbose = false,
}) {
  if (base != null) {
    stdout.writeln('Comparing against $base');
  }
  if (changed.isNotEmpty) {
    stdout.writeln('Changed files: ${changed.length}');
    if (verbose) {
      for (final path in changed) {
        stdout.writeln('  $path');
      }
    }
  }
  if (reason != null) {
    stdout.writeln('Selection: $reason');
  }
  stdout.writeln('Selected tests: ${selected.length} of $total');
}

void _printUsage() {
  stdout.writeln('''
Selects (and optionally runs) the tests affected by the changes on this branch.

Usage: dart run tool/affected_tests.dart [options]

Options:
  --base <ref>   Compare against <ref> (default: the upstream branch, then
                 origin/development, origin/production, HEAD~1)
  --all          Select the full suite
  --list         Print the selected test paths, one per line
  --run          Run the selected tests with `flutter test`
  --coverage     With --run, pass --coverage to `flutter test`
  --verbose      Print every changed file
  -h, --help     Show this help

The graph follows import/export/part directives, so a test is selected when any
file it reaches changed, including through barrel files. Changes to pubspec*,
analysis_options.yaml, dart_test.yaml, l10n.yaml, .arb files or assets/ fall
back to the full suite.''');
}

void _warn(String message) {
  stderr.writeln('warning: $message');
}

class _Options {
  _Options({
    this.base,
    this.all = false,
    this.run = false,
    this.list = false,
    this.coverage = false,
    this.verbose = false,
    this.help = false,
  });

  final String? base;
  final bool all;
  final bool run;
  final bool list;
  final bool coverage;
  final bool verbose;
  final bool help;

  factory _Options.parse(List<String> argv) {
    String? base;
    var all = false;
    var run = false;
    var list = false;
    var coverage = false;
    var verbose = false;
    var help = false;

    for (var i = 0; i < argv.length; i++) {
      final arg = argv[i];
      if (arg == '--base') {
        if (i + 1 >= argv.length) {
          _usageError('--base requires a ref');
        }
        base = argv[++i];
      } else if (arg.startsWith('--base=')) {
        base = arg.substring('--base='.length);
      } else if (arg == '--all') {
        all = true;
      } else if (arg == '--run') {
        run = true;
      } else if (arg == '--list') {
        list = true;
      } else if (arg == '--coverage') {
        coverage = true;
      } else if (arg == '--verbose') {
        verbose = true;
      } else if (arg == '-h' || arg == '--help') {
        help = true;
      } else {
        _usageError('unknown argument "$arg"');
      }
    }

    return _Options(
      base: base,
      all: all,
      run: run,
      list: list,
      coverage: coverage,
      verbose: verbose,
      help: help,
    );
  }
}

Never _usageError(String message) {
  stderr.writeln('error: $message');
  _printUsage();
  exit(64);
}

/// Import graph of `lib/` and `test/`.
class _TestGraph {
  _TestGraph(this._dependencies, this.tests);

  /// file -> files it imports, exports or is composed of.
  final Map<String, Set<String>> _dependencies;
  final List<String> tests;

  static _TestGraph scan() {
    final files = <String>[];
    for (final dir in const ['lib', 'test']) {
      final directory = Directory(dir);
      if (!directory.existsSync()) continue;
      for (final entity in directory.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          files.add(_normalize(entity.path));
        }
      }
    }

    final dependencies = <String, Set<String>>{};
    void addEdge(String from, String to) {
      (dependencies[from] ??= <String>{}).add(to);
    }

    for (final file in files) {
      final String content;
      try {
        content = File(file).readAsStringSync();
      } on FileSystemException {
        continue;
      }
      for (var line in const LineSplitter().convert(content)) {
        final match = _directivePattern.firstMatch(line);
        if (match == null) continue;

        final kind = match.group(1)!;
        final rest = match.group(2)!;
        final uris = _uriPattern
            .allMatches(rest)
            .map((m) => m.group(1)!)
            .toList();
        if (uris.isEmpty) continue;

        for (final uri in uris) {
          final resolved = _resolve(uri, file);
          if (resolved == null) continue;
          if (kind == 'part') {
            // A library and its parts are one compilation unit: changing either
            // one affects everyone importing the other.
            addEdge(file, resolved);
            addEdge(resolved, file);
          } else {
            // import, export and `part of` all mean "file depends on resolved".
            addEdge(file, resolved);
          }
        }
      }
    }

    final tests =
        files
            .where(
              (path) => path.startsWith('test/') && path.endsWith('_test.dart'),
            )
            .toList()
          ..sort();
    return _TestGraph(dependencies, tests);
  }

  /// Test files that reach at least one changed file.
  List<String> affectedTests(List<String> changed) {
    final dependents = <String, Set<String>>{};
    _dependencies.forEach((from, targets) {
      for (final target in targets) {
        (dependents[target] ??= <String>{}).add(from);
      }
    });

    final seen = <String>{};
    final queue = <String>[];
    for (final path in changed) {
      final normalized = _normalize(path);
      if (seen.add(normalized)) queue.add(normalized);
    }

    final selected = <String>{};
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      if (current.startsWith('test/') &&
          current.endsWith('_test.dart') &&
          File(current).existsSync()) {
        selected.add(current);
      }
      for (final dependent in dependents[current] ?? const <String>{}) {
        if (seen.add(dependent)) queue.add(dependent);
      }
    }

    return selected.toList()..sort();
  }

  /// Every file a test reaches, used to flag changed files without coverage.
  Set<String> reachableFromTests() {
    final visited = <String>{};
    final queue = <String>[...tests];
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      for (final target in _dependencies[current] ?? const <String>{}) {
        if (visited.add(target)) queue.add(target);
      }
    }
    return visited;
  }
}

String? _resolve(String uri, String fromFile) {
  if (uri.startsWith('dart:')) return null;
  if (uri.startsWith('package:$_packageName/')) {
    return _normalize('lib/${uri.substring('package:$_packageName/'.length)}');
  }
  if (uri.contains(':')) return null; // another package, resolved by pub

  final slash = fromFile.lastIndexOf('/');
  final directory = slash < 0 ? '' : fromFile.substring(0, slash);
  return _normalize('$directory/$uri');
}

String _normalize(String path) {
  final segments = <String>[];
  for (final segment in path.replaceAll('\\', '/').split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (segments.isNotEmpty) segments.removeLast();
      continue;
    }
    segments.add(segment);
  }
  return segments.join('/');
}

bool _needsFullSuite(String path) {
  final normalized = _normalize(path);
  final name = normalized.split('/').last;
  if (_fullSuiteFiles.contains(name)) return true;
  if (normalized.endsWith('.arb')) return true;
  if (normalized.startsWith('assets/')) return true;
  return false;
}

String? _resolveBase(String? requested) {
  final candidates = <String>[
    ?requested,
    if (requested == null) ...['@{upstream}', 'origin/development'],
    if (requested == null) ...['origin/production', 'HEAD~1'],
  ];

  for (final ref in candidates) {
    if (!_refExists(ref)) {
      if (requested != null) return null;
      continue;
    }
    final mergeBase = _gitResult(['merge-base', ref, 'HEAD']);
    if (mergeBase.exitCode == 0 &&
        (mergeBase.stdout as String).trim().isNotEmpty) {
      return (mergeBase.stdout as String).trim();
    }
    final resolved = _gitResult(['rev-parse', ref]);
    if (resolved.exitCode == 0) {
      return (resolved.stdout as String).trim();
    }
  }
  return null;
}

bool _refExists(String ref) {
  final result = _gitResult([
    'rev-parse',
    '--verify',
    '--quiet',
    '$ref^{commit}',
  ]);
  return result.exitCode == 0;
}

List<String> _changedFiles(String base) {
  final changed = <String>{
    ..._gitLines([
      'diff',
      '--name-only',
      '--no-renames',
      '--diff-filter=ACMRD',
      '$base..HEAD',
    ]),
    ..._gitLines([
      'diff',
      '--name-only',
      '--no-renames',
      '--diff-filter=ACMRD',
      'HEAD',
    ]),
    ..._gitLines(['ls-files', '--others', '--exclude-standard']),
  };

  final out = <String>[];
  for (final path in changed) {
    final normalized = _normalize(path);
    if (normalized.isEmpty) continue;
    if (!normalized.startsWith('lib/') &&
        !normalized.startsWith('test/') &&
        !_needsFullSuite(normalized)) {
      continue;
    }
    out.add(normalized);
  }
  out.sort();
  return out;
}

Iterable<String> _gitLines(List<String> args) sync* {
  final result = _gitResult(args);
  if (result.exitCode != 0) return;
  for (final line in const LineSplitter().convert(result.stdout as String)) {
    if (line.trim().isNotEmpty) yield line.trim();
  }
}

ProcessResult _gitResult(List<String> args) {
  try {
    return Process.runSync(
      'git',
      args,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
  } on ProcessException {
    return ProcessResult(0, 1, '', 'git not available');
  }
}
