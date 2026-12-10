import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/number/number_stepper.dart';

void main() {
  testWidgets('renders', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: NumberStepper(value: 1, step: 1, min: 0, max: 10, onChanged: (_) {})),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NumberStepper), findsOneWidget);
  });
}
