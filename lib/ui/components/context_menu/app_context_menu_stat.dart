import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/context_menu/app_context_menu.dart';
import 'package:novyse/ui/components/effects/app_backdrop_blur.dart';
import 'package:novyse/ui/components/huge_icon.dart';

class AppMenuStat extends StatelessWidget {
  const AppMenuStat({super.key, required this.icon, required this.text});

  final List<List<dynamic>> icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppMenuTokens.borderRadius),
      child: BackdropFilter(
        filterConfig: appBackdropBlur(),
        child: Container(
          height: AppMenuTokens.itemHeight,
          padding: const EdgeInsets.symmetric(
            horizontal: AppMenuTokens.padding * 2,
          ),
          decoration: BoxDecoration(
            color: appGlassFill(colorScheme, AppGlass.menuFillOpacity),
            borderRadius: BorderRadius.circular(AppMenuTokens.borderRadius),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              AppHugeIcon(icon: icon, size: 20, color: colorScheme.onSurface),
              const SizedBox(width: 10),
              Text(
                text,
                style:
                    theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurface,
                    ) ??
                    TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurface,
                    ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
