/// مكوّنات واجهة متكررة: أزرار، بطاقات، مبالغ، شارات، حالات فارغة،
/// لافتات العكس (Undo) والتحذير. كلها بنايات لمس 48–56 نقطة.
library;

import 'package:flutter/material.dart';

import '../../core/money.dart';
import 'tokens.dart';
import 'typography.dart';

/// بطاقة خلفية خفيفة بحدود مرسومة يدويًا.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.color,
    this.borderColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = color ?? theme.colorScheme.surface;
    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: borderColor ?? theme.dividerColor.withOpacity(0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// زر رئيسي كبير.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.expand = true,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: AppSpacing.tapTarget + 8,
      width: expand ? double.infinity : null,
      child: FilledButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : icon == null
                ? null
                : Icon(icon, size: 20),
        label: Text(
          label,
          style: AppText.body(size: 16, color: Colors.white, weight: FontWeight.w600),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.terracotta,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        ),
      ),
    );
  }
}

/// زر ثانوي خفيف.
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.color = AppColors.teal,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSpacing.tapTarget,
      width: expand ? double.infinity : null,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: icon == null ? null : Icon(icon, size: 18),
        label: Text(
          label,
          style: AppText.body(
            size: 15,
            color: color,
            weight: FontWeight.w600,
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color.withOpacity(0.55)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        ),
      ),
    );
  }
}

/// زر نصي صغير (إجراءات ثانوية).
class TextAction extends StatelessWidget {
  const TextAction({
    super.key,
    required this.label,
    this.onPressed,
    this.color,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolved = danger ? AppColors.tomato : (color ?? theme.colorScheme.secondary);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
        minimumSize: const Size(0, AppSpacing.tapTarget),
      ),
      child: Text(
        label,
        style: AppText.body(size: 13, color: resolved, weight: FontWeight.w600),
      ),
    );
  }
}

/// شريحة تراكب على الشاشة العلوية (مثال: نجاح/تحذير قصير).
class SliverBanner extends StatelessWidget {
  const SliverBanner({
    super.key,
    required this.message,
    this.tone = BannerTone.info,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final BannerTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (background, foreground) = switch (tone) {
      BannerTone.info => (theme.colorScheme.surface, theme.colorScheme.onSurface),
      BannerTone.success => (AppColors.olive.withOpacity(0.18), AppColors.olive),
      BannerTone.warning => (AppColors.tomato.withOpacity(0.16), AppColors.tomato),
      BannerTone.partnerTwo => (AppColors.teal.withOpacity(0.14), AppColors.teal),
    };
    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: foreground.withOpacity(0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Text(message, style: AppText.roman(size: 14, color: foreground)),
            ),
            if (actionLabel != null)
              TextButton(
                onPressed: onAction,
                child: Text(
                  actionLabel!,
                  style: AppText.body(size: 13, color: foreground, weight: FontWeight.w700),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum BannerTone { info, success, warning, partnerTwo }

/// شريط «تراجع» الذي يظهر بعد كل عملية لمدة عشر ثوانٍ.
class UndoBanner extends StatelessWidget {
  const UndoBanner({
    super.key,
    required this.secondsLeft,
    required this.label,
    required this.onUndo,
    required this.onCommit,
  });

  final int secondsLeft;
  final String label;
  final VoidCallback onUndo;
  final VoidCallback onCommit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppColors.honey.withOpacity(0.22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: AppColors.honey.withOpacity(0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppText.body(size: 14, weight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    'اضغط «تراجع» خلال $secondsLeft ثانية',
                    style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.8)),
                  ),
                ],
              ),
            ),
            TextAction(
              label: 'تراجع',
              color: AppColors.tomato,
              danger: true,
              onPressed: onUndo,
            ),
            const SizedBox(width: AppSpacing.xs),
            TextAction(label: 'احفظ', onPressed: onCommit),
          ],
        ),
      ),
    );
  }
}

/// مبلغ محاذى لليمين، بأرقام جدولية.
class AmountText extends StatelessWidget {
  const AmountText({
    super.key,
    required this.minor,
    this.size = 18,
    this.weight = FontWeight.w600,
    this.color,
    this.useArabicDigits = false,
    this.showSign = false,
    this.suffix,
    this.style,
  });

  final int minor;
  final double size;
  final FontWeight weight;
  final Color? color;
  final bool useArabicDigits;
  final bool showSign;
  final String? suffix;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedColor = color ?? theme.colorScheme.onSurface;
    final body = style ??
        AppText.amount(
          size: size,
          color: resolvedColor,
          weight: weight,
          useArabicDigits: useArabicDigits,
        );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: formatMinor(
              minor,
              useArabicDigits: useArabicDigits,
              showSign: showSign,
            ),
            style: body,
          ),
          if (suffix != null)
            TextSpan(
              text: ' $suffix',
              style: AppText.body(
                size: (size * 0.62).clamp(11.0, 15.0).toDouble(),
                color: resolvedColor.withOpacity(0.75),
                weight: FontWeight.w500,
              ),
            ),
        ],
      ),
      textAlign: TextAlign.right,
      textDirection: TextDirection.rtl,
    );
  }
}

/// سلسلة من الشارات.
class Chip extends StatelessWidget {
  const Chip({
    super.key,
    required this.label,
    this.icon,
    this.color = AppColors.terracotta,
    this.tone = ChipTone.soft,
    this.onTap,
    this.selected = false,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final ChipTone tone;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final background = switch (tone) {
      ChipTone.soft => color.withOpacity(0.14),
      ChipTone.outline => Colors.transparent,
      ChipTone.solid => color,
    };
    final foreground = tone == ChipTone.solid ? Colors.white : color;
    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        side: BorderSide(
          color: tone == ChipTone.outline ? color.withOpacity(0.6) : Colors.transparent,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: AppText.body(size: 12.5, color: foreground, weight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum ChipTone { soft, outline, solid }

/// تبويب/شريحة مع أيقونة ورقم.
class StatPill extends StatelessWidget {
  const StatPill({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color,
    this.accent = false,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? color;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolved = color ?? theme.colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: accent ? resolved.withOpacity(0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: theme.dividerColor.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: resolved),
            const SizedBox(width: 6),
          ],
          Text(label, style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7))),
          const SizedBox(width: 8),
          Text(value, style: AppText.body(size: 13, color: resolved, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// حالة فارغة مع رسمة بسيطة ونص دافي.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.receipt_long_outlined,
    this.actionLabel,
    this.onAction,
    this.illustration,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? illustration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.xxl),
      child: Column(
        children: [
          if (illustration != null) ...[
            illustration!,
            const SizedBox(height: AppSpacing.lg),
          ] else
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                border: Border.all(color: theme.dividerColor.withOpacity(0.6)),
              ),
              child: Icon(icon, size: 36, color: theme.colorScheme.onSurface.withOpacity(0.55)),
            ),
          const SizedBox(height: AppSpacing.lg),
          Text(title, textAlign: TextAlign.center, style: AppText.display(size: 21, color: theme.colorScheme.onSurface)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.roman(size: 14, color: theme.colorScheme.onSurface.withOpacity(0.72)),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: AppSpacing.lg),
            SoftButton(label: actionLabel!, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}

/// شريط تقدم سهل.
class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.value,
    this.height = 10,
    this.color = AppColors.teal,
    this.trackColor,
    this.label,
  });

  final double value;
  final double height;
  final Color color;
  final Color? trackColor;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clamped = value.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
          child: LinearProgressIndicator(
            value: clamped.toDouble(),
            minHeight: height,
            backgroundColor: trackColor ?? theme.colorScheme.surface,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              label!,
              style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
            ),
          ),
      ],
    );
  }
}

/// بطاقة قائمة (صف) مع أيقونة وبيان فرعي.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.icon,
    this.onTap,
    this.iconColor,
    this.showChevron = false,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color? iconColor;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (iconColor ?? theme.colorScheme.primary).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Icon(icon, size: 20, color: iconColor ?? theme.colorScheme.primary),
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.body(size: 15, weight: FontWeight.w600)),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
              if (showChevron)
                Icon(Icons.chevron_right, color: theme.colorScheme.onSurface.withOpacity(0.5)),
            ],
          ),
        ),
      ),
    );
  }
}

/// حاوية شريط علوي قابل للثني مع عنوان.
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onClose,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onClose;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.display(size: 22, color: theme.colorScheme.onSurface)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
          if (onClose != null)
            IconButton(
              onPressed: onClose,
              icon: const Icon(Icons.close),
              tooltip: 'إغلاق',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            ),
        ],
      ),
    );
  }
}

/// حقل نصّ عام.
class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.keyboard,
    this.obscure = false,
    this.onChanged,
    this.textAlign,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final TextInputType? keyboard;
  final bool obscure;
  final ValueChanged<String>? onChanged;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Text(
            label,
            style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.75), weight: FontWeight.w600),
          ),
        ),
        TextField(
          controller: controller,
          keyboardType: keyboard,
          obscureText: obscure,
          onChanged: onChanged,
          textAlign: textAlign ?? TextAlign.right,
          textDirection: TextDirection.rtl,
          style: AppText.body(size: 16),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.body(size: 15, color: theme.colorScheme.onSurface.withOpacity(0.4)),
            suffixIcon: obscure
                ? IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.visibility_outlined),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// فاصل صغير.
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Divider(color: color, height: 1);
  }
}
