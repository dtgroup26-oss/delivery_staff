import 'package:material_ui/material_ui.dart';

import '../theme.dart';

enum ButtonLook {
  primary(AppColors.brand, AppColors.text, AppColors.brand),
  secondary(AppColors.brandLight, AppColors.text, AppColors.brand),
  success(AppColors.success, AppColors.white, AppColors.success),
  danger(AppColors.danger, AppColors.white, AppColors.danger),
  outline(AppColors.white, AppColors.text, AppColors.border);

  const ButtonLook(this.background, this.foreground, this.border);
  final Color background, foreground, border;
}

enum ButtonSize {
  small(40, FontSize.sm, Space.md),
  normal(52, FontSize.lg, Space.lg),
  big(64, FontSize.xl, Space.lg);

  const ButtonSize(this.height, this.font, this.padding);
  final double height, font, padding;
}

class AppButton extends StatelessWidget {
  const AppButton(
    this.title, {
    super.key,
    required this.onPressed,
    this.look = ButtonLook.primary,
    this.size = ButtonSize.normal,
    this.busy = false,
  });

  final String title;
  final VoidCallback? onPressed;
  final ButtonLook look;
  final ButtonSize size;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: TextButton(
        onPressed: enabled ? onPressed : null,
        style: TextButton.styleFrom(
          backgroundColor: look.background,
          foregroundColor: look.foreground,
          disabledForegroundColor: look.foreground,
          disabledBackgroundColor: look.background,
          minimumSize: Size(0, size.height),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.symmetric(horizontal: size.padding),
          textStyle: TextStyle(fontSize: size.font, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Corner.md),
            side: BorderSide(color: look.border, width: 1.5),
          ),
        ),
        child: busy
            ? SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 3, color: look.foreground),
              )
            : Text(title, textAlign: TextAlign.center),
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.children, this.spacing = Space.sm, this.padding = Space.lg});

  final List<Widget> children;
  final double spacing, padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(padding),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(Corner.lg),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: spacing, children: children),
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, required this.color, required this.background});

  final String label;
  final Color color, background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
    child: Text(
      label,
      style: textStyle(FontSize.sm, weight: FontWeight.w700, color: color),
    ),
  );
}

enum BannerTone {
  warning(AppColors.warningLight, AppColors.warning),
  danger(AppColors.dangerLight, AppColors.danger),
  info(AppColors.brandLight, AppColors.brandDark);

  const BannerTone(this.background, this.accent);
  final Color background, accent;
}

class AppBanner extends StatelessWidget {
  const AppBanner(
    this.text, {
    super.key,
    this.tone = BannerTone.warning,
    this.action,
    this.onAction,
    this.onClose,
  });

  final String text;
  final BannerTone tone;
  final String? action;
  final VoidCallback? onAction, onClose;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Corner.md),
    child: Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: tone.background,
        border: Border(left: BorderSide(color: tone.accent, width: 5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: textStyle(FontSize.md, weight: FontWeight.w600)),
          ),
          if (action != null && onAction != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                action!,
                style: textStyle(FontSize.md, weight: FontWeight.w800, color: tone.accent),
              ),
            ),
          if (onClose != null)
            IconButton(
              onPressed: onClose,
              tooltip: 'Dismiss',
              icon: const Icon(Icons.close, size: 20, color: AppColors.textMuted),
            ),
        ],
      ),
    ),
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: textStyle(FontSize.sm, weight: FontWeight.w600, color: AppColors.textMuted),
  );
}

/// Shows nothing while [text] is null.
class ErrorText extends StatelessWidget {
  const ErrorText(this.text, {super.key});
  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Text(
          text!,
          style: textStyle(FontSize.md, weight: FontWeight.w600, color: AppColors.danger),
        );
}

/// A name on the left and its value on the right.
class DetailRow extends StatelessWidget {
  const DetailRow(this.name, this.value, {super.key, this.danger = false});
  final String name, value;
  final bool danger;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.md,
    children: [
      Text(name, style: textStyle(FontSize.md, color: AppColors.textMuted)),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: textStyle(
            FontSize.md,
            weight: FontWeight.w700,
            color: danger ? AppColors.danger : AppColors.text,
          ),
        ),
      ),
    ],
  );
}

class Loading extends StatelessWidget {
  const Loading({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: AppColors.brand));
}

/// Scrolling page content that can always be pulled down to refresh.
class RefreshableList extends StatelessWidget {
  const RefreshableList({super.key, required this.onRefresh, required this.children});
  final Future<void> Function() onRefresh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    color: AppColors.brandDark,
    child: PageList(children: children),
  );
}

class PageList extends StatelessWidget {
  const PageList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: EdgeInsets.fromLTRB(
      Space.lg,
      Space.lg,
      Space.lg,
      Space.xl + MediaQuery.paddingOf(context).bottom,
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: Space.md, children: children),
  );
}

/// Two-button question. Returns true only when the rider chose [yes].
Future<bool> ask(
  BuildContext context, {
  required String title,
  required String text,
  required String yes,
  String no = 'Cancel',
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text, style: textStyle(FontSize.md)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(no)),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: danger ? TextButton.styleFrom(foregroundColor: AppColors.danger) : null,
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

Future<void> showBottomPanel(BuildContext context, Widget child) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.bg,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Corner.lg))),
  builder: (context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      Space.lg,
      Space.lg,
      Space.lg,
      Space.lg + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom,
    ),
    child: child,
  ),
);
