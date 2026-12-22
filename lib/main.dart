import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/bootstrap/startup_tasks.dart';
import 'package:novyse/core/logging/log_bootstrap.dart';
import 'package:novyse/ui/components/startup/startup_gate.dart';

void main(List<String> args) {
  LogBootstrap.runGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    prepareStartup();
    runApp(ProviderScope(child: StartupGate(args: args)));
  });
}
