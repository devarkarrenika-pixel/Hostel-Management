import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.iconAtEnd = false,
    this.outlined = false,
    this.danger = false,
    this.small = false,
  });

  final String   label;
  final VoidCallback? onPressed;
  final bool     loading;
  final IconData? icon;
  final bool     iconAtEnd;
  final bool     outlined;
  final bool     danger;
  final bool     small;

  @override
  Widget build(BuildContext context) {
    final padding = small
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 10)
        : const EdgeInsets.symmetric(horizontal: 24, vertical: 14);

    final content = loading
        ? SizedBox(
            width: 20, height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: outlined ? AppColors.primary : Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null && !iconAtEnd) ...[
                Icon(icon, size: small ? 16 : 18),
                const SizedBox(width: 8),
              ],
              Text(label, style: TextStyle(fontSize: small ? 13 : 15, fontWeight: FontWeight.w600)),
              if (icon != null && iconAtEnd) ...[
                const SizedBox(width: 8),
                Icon(icon, size: small ? 16 : 18),
              ],
            ],
          );

    if (outlined) {
      return OutlinedButton(
        onPressed: loading ? null : onPressed,
        style: OutlinedButton.styleFrom(padding: padding),
        child: content,
      );
    }

    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: danger ? AppColors.error : AppColors.primary,
        padding: padding,
      ),
      child: content,
    );
  }
}
