import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/huge_icon.dart';

void main() {
  testWidgets('renders', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AppHugeIcon(icon: HugeIcons.strokeRoundedHome01),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppHugeIcon), findsOneWidget);
  });
}
