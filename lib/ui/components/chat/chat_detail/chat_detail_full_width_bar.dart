import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/effects/app_backdrop_blur.dart';

class ChatDetailFullWidthBar extends StatelessWidget {
  const ChatDetailFullWidthBar({super.key, this.text = 'Testo di prova'});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: BackdropFilter(
        filterConfig: appBackdropBlur(),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: scheme.outline.withValues(alpha: 0.25)),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              color: scheme.onSurface.withValues(alpha: 0.85),
            ),
          ),
        ),
      ),
    );
  }
}
