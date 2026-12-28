import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Colors of the settings screen.
abstract final class SettingsColors {
  static const background = Color(0xFF0B0C0E);
  static const panel = Color(0xFF15171A);
  static const control = Color(0xFF2B2E33);
  static const switchOff = Color(0xFF3A3E45);
  static const text = Color(0xFFF3F4F6);
  static const mutedText = Color(0xFFA9AFB8);
  static const accent = Color(0xFFFFC857);
  static const onAccent = Color(0xFF1C1503);
}

/// Scales the settings controls to the screen.
///
/// Photo frames often report a full HD screen with a density of 1.0, which
/// makes regular Material text tiny. All sizes in the settings are therefore
/// given for a 1920x1080 screen and scaled down on smaller screens.
class SettingsScale extends InheritedWidget {
  const SettingsScale({super.key, required this.scale, required super.child});

  final double scale;

  static double factorFor(Size screen) =>
      (screen.shortestSide / 1080).clamp(0.6, 1.0);

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScale>()?.scale ?? 1;

  /// Size for something that has to be touched, never below 48.
  static double touch(BuildContext context, double size) =>
      math.max(48, size * of(context));

  @override
  bool updateShouldNotify(SettingsScale oldWidget) => scale != oldWidget.scale;
}

ThemeData settingsTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: SettingsColors.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: SettingsColors.accent,
    onPrimary: SettingsColors.onAccent,
    surface: SettingsColors.panel,
    onSurface: SettingsColors.text,
    onSurfaceVariant: SettingsColors.mutedText,
    outlineVariant: SettingsColors.control,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: SettingsColors.background,
    dividerColor: SettingsColors.control,
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 56)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(minimumSize: const Size(64, 56)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(minimumSize: const Size(64, 56)),
    ),
  );
}

/// Rounded box around related settings, with lines between the rows.
class SettingsPanel extends StatelessWidget {
  const SettingsPanel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    return Material(
      color: SettingsColors.panel,
      borderRadius: BorderRadius.circular(24 * s),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8 * s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, child) in children.indexed) ...[
              if (index > 0)
                Divider(height: 1, indent: 32 * s, endIndent: 32 * s),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// A setting with its title on the left and its control on the right,
/// or below the title if [stacked].
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.control,
    this.stacked = false,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? control;
  final bool stacked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: TextStyle(fontSize: 28 * s, height: 1.2)),
        if (subtitle != null) ...[
          SizedBox(height: 4 * s),
          SettingsHint(subtitle!),
        ],
      ],
    );

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 96 * s),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32 * s, vertical: 14 * s),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label,
                    if (control != null) ...[
                      SizedBox(height: 16 * s),
                      control!,
                    ],
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: label),
                    if (control != null) ...[
                      SizedBox(width: 24 * s),
                      control!,
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

/// Smaller explanatory text.
class SettingsHint extends StatelessWidget {
  const SettingsHint(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 22 * SettingsScale.of(context),
      height: 1.3,
      color: color ?? SettingsColors.mutedText,
    ),
  );
}

/// On/off setting. The whole row can be tapped.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    final enabled = onChanged != null;
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        enabled: enabled,
        child: SettingsRow(
          title: title,
          subtitle: subtitle,
          onTap: enabled ? () => onChanged!(!value) : null,
          control: Opacity(
            opacity: enabled ? 1 : 0.4,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 104 * s,
              height: 60 * s,
              padding: EdgeInsets.all(6 * s),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: value ? SettingsColors.accent : SettingsColors.switchOff,
              ),
              child: Container(
                width: 48 * s,
                height: 48 * s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: value
                      ? SettingsColors.onAccent
                      : const Color(0xFFC9CED6),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsChoice<T> {
  const SettingsChoice(this.value, this.label, {this.child});

  final T value;
  final String label;

  /// Shown instead of [label], which then only describes the button.
  final Widget? child;
}

/// Row of buttons of which one is selected.
class SettingsChoices<T> extends StatelessWidget {
  const SettingsChoices({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.fill = false,
  });

  final List<SettingsChoice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  /// Spread the buttons over the whole width if they fit side by side.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    final gap = 10 * s;
    final buttons = [
      for (final choice in choices)
        SettingsButton(
          label: choice.label,
          selected: choice.value == selected,
          padding: 14,
          onPressed: () => onSelected(choice.value),
          child: choice.child,
        ),
    ];
    if (!fill) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: gap,
        children: buttons,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final fits = constraints.maxWidth >= choices.length * 120 * s;
        return fits
            ? Row(
                spacing: gap,
                children: [for (final b in buttons) Expanded(child: b)],
              )
            : Wrap(spacing: gap, runSpacing: gap, children: buttons);
      },
    );
  }
}

/// Large touch button. [selected] is null for a button that is not a choice.
class SettingsButton extends StatelessWidget {
  const SettingsButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected,
    this.padding = 32,
    this.child,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool? selected;
  final double padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    final size = SettingsScale.touch(context, 68);
    final highlighted = selected ?? false;
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: highlighted
              ? SettingsColors.accent
              : SettingsColors.control,
          foregroundColor: highlighted
              ? SettingsColors.onAccent
              : SettingsColors.text,
          minimumSize: Size(size, size),
          padding: EdgeInsets.symmetric(horizontal: padding * s),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16 * s),
          ),
          textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontSize: 24 * s,
          ),
        ),
        child: child == null
            ? FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1))
            : Semantics(label: label, child: child),
      ),
    );
  }
}

/// Minus and plus buttons around a value.
class SettingsStepper extends StatelessWidget {
  const SettingsStepper({
    super.key,
    required this.value,
    required this.lessLabel,
    required this.moreLabel,
    required this.onLess,
    required this.onMore,
    this.onValueTap,
  });

  final String value;
  final String lessLabel;
  final String moreLabel;
  final VoidCallback? onLess;
  final VoidCallback? onMore;
  final VoidCallback? onValueTap;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsButton(
          label: lessLabel,
          padding: 0,
          onPressed: onLess,
          child: Icon(Icons.remove, size: 32 * s),
        ),
        SizedBox(
          width: 168 * s,
          height: SettingsScale.touch(context, 68),
          child: InkWell(
            onTap: onValueTap,
            borderRadius: BorderRadius.circular(16 * s),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 30 * s,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
        SettingsButton(
          label: moreLabel,
          padding: 0,
          onPressed: onMore,
          child: Icon(Icons.add, size: 32 * s),
        ),
      ],
    );
  }
}

/// Buttons for the four corners of the screen.
class SettingsCornerChoices extends StatelessWidget {
  const SettingsCornerChoices({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  /// Labels by position ('topLeft', 'topRight', 'bottomLeft', 'bottomRight').
  final Map<String, String> labels;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    return SettingsChoices<String>(
      selected: selected,
      onSelected: onSelected,
      choices: [
        for (final MapEntry(key: position, value: label) in labels.entries)
          SettingsChoice(
            position,
            label,
            child: CustomPaint(
              size: Size(40 * s, 28 * s),
              painter: _CornerPainter(
                position: position,
                color: position == selected
                    ? SettingsColors.onAccent
                    : SettingsColors.text,
              ),
            ),
          ),
      ],
    );
  }
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter({required this.position, required this.color});

  final String position;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 40;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(1.5 * unit),
        Radius.circular(4 * unit),
      ),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * unit,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        (position.endsWith('Left') ? 6 : 22) * unit,
        (position.startsWith('top') ? 6 : 15) * unit,
        12 * unit,
        7 * unit,
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_CornerPainter oldDelegate) =>
      position != oldDelegate.position || color != oldDelegate.color;
}
