import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// The building blocks every screen is made of.
///
/// One rounded surface, one pill button, one segmented control, one entrance
/// animation. A screen composes them and stays free of decoration code, so the
/// whole app moves and looks the same.

/// Fades and lifts its child into place once, on first build.
///
/// A stagger comes from [index]: the first item starts immediately, each later
/// one a beat after. It runs once, never in a loop, so the app is still.
class NvAppear extends StatelessWidget {
  const NvAppear({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 16,
  });

  final Widget child;
  final int index;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final start = (index * 0.09).clamp(0.0, 0.5).toDouble();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 520 + (index * 60)),
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      builder: (context, value, inner) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, offsetY * (1 - value)), child: inner),
      ),
      child: child,
    );
  }
}

/// The one surface in the app: 26 px corners, a hairline edge, no shadow.
class NvSurface extends StatelessWidget {
  const NvSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 26,
    this.color,
    this.onTap,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final VoidCallback? onTap;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final content = Padding(padding: padding, child: child);
    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? palette.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: palette.hairline),
      ),
      child: clip
          ? ClipRRect(borderRadius: BorderRadius.circular(radius), child: child)
          : content,
    );
    if (onTap == null) {
      return decorated;
    }
    return NvPressable(onTap: onTap, radius: radius, child: decorated);
  }
}

/// Shrinks a touch while it is held. Small, and enough to feel alive.
class NvPressable extends StatefulWidget {
  const NvPressable({
    super.key,
    required this.child,
    required this.onTap,
    this.radius = 26,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;

  @override
  State<NvPressable> createState() => _NvPressableState();
}

class _NvPressableState extends State<NvPressable> {
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _held = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _held = false),
      onTapCancel: widget.onTap == null ? null : () => setState(() => _held = false),
      child: AnimatedScale(
        scale: _held ? 0.985 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// A small uppercase label that names the group under it.
class NvSectionLabel extends StatelessWidget {
  const NvSectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: palette.inkMuted,
          letterSpacing: 0.6,
          fontWeight: FontWeight.w600,
          fontSize: 11.5,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(text, style: style)),
          ?trailing,
        ],
      ),
    );
  }
}

/// Rows that belong together, separated by hairlines instead of gaps.
class NvGroup extends StatelessWidget {
  const NvGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final rows = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (index > 0) {
        rows.add(Padding(
          padding: const EdgeInsets.only(left: 18),
          child: Divider(height: 1, thickness: 1, color: palette.hairline),
        ));
      }
      rows.add(children[index]);
    }
    return NvSurface(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
    );
  }
}

/// One line in a group: an optional icon, a title, a subtitle, and one action.
class NvRow extends StatelessWidget {
  const NvRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final titleStyle = text.titleSmall?.copyWith(
      fontSize: 15.5,
      color: destructive ? palette.danger : palette.ink,
    );
    final row = Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          if (leading != null) ...<Widget>[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: titleStyle),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: text.bodySmall?.copyWith(color: palette.inkMuted)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[const SizedBox(width: 12), trailing!],
          if (trailing == null && onTap != null)
            Icon(Icons.chevron_right_rounded, size: 22, color: palette.inkMuted.withValues(alpha: 0.7)),
        ],
      ),
    );
    if (onTap == null) {
      return row;
    }
    return NvPressable(onTap: onTap, radius: 0, child: row);
  }
}

/// A titled group of rows, ready to sit in a list.
class NvSection extends StatelessWidget {
  const NvSection({super.key, required this.label, required this.children, this.footnote});

  final String label;
  final List<Widget> children;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NvSectionLabel(label),
        NvGroup(children: children),
        if (footnote != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
            child: Text(
              footnote!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: palette.inkMuted),
            ),
          ),
      ],
    );
  }
}

/// A label with a coloured dot, used for every connection state.
class NvStatusPill extends StatelessWidget {
  const NvStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.trailing,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: palette.isDark ? 0.14 : 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null)
            Icon(icon, size: 14, color: color)
          else
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          const SizedBox(width: 8),
          Text(
            label,
            style: text.labelLarge?.copyWith(color: color, fontSize: 12.5, letterSpacing: 0.1),
          ),
          if (trailing != null) ...<Widget>[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// A quiet chip, for metadata on top of a photo or under a title.
class NvChip extends StatelessWidget {
  const NvChip(this.label, {super.key, this.onDark = true, this.icon});

  final String label;
  final bool onDark;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final foreground = onDark ? Colors.white : palette.inkMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: onDark ? Colors.black.withValues(alpha: 0.55) : palette.surfaceRaised,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: onDark ? Colors.white.withValues(alpha: 0.14) : palette.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 11, color: foreground),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
          ),
        ],
      ),
    );
  }
}

/// One choice of a segmented control.
class NvSegment<T> {
  const NvSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Apple's segmented control: a sliding pill inside a track, one tap to switch.
class NvSegmented<T> extends StatelessWidget {
  const NvSegmented({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.height = 44,
  });

  final List<NvSegment<T>> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final selectedIndex = segments.indexWhere((segment) => segment.value == value);
    final count = segments.length;

    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.surfaceRaised,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.hairline),
      ),
      child: Stack(
        children: <Widget>[
          AnimatedAlign(
            alignment: count == 1
                ? Alignment.center
                : Alignment(-1 + (2 * math.max(selectedIndex, 0)) / (count - 1), 0),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 1 / count,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: palette.isDark ? const Color(0xFF3B3B46) : Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: palette.hairline),
                  boxShadow: palette.isDark
                      ? null
                      : <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
              ),
            ),
          ),
          Row(
            children: <Widget>[
              for (var index = 0; index < count; index++)
                Expanded(
                  child: Semantics(
                    selected: index == selectedIndex,
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(segments[index].value),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (segments[index].icon != null) ...<Widget>[
                              Icon(
                                segments[index].icon,
                                size: 15,
                                color: index == selectedIndex ? palette.ink : palette.inkMuted,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              segments[index].label,
                              style: text.titleSmall?.copyWith(
                                fontSize: 14,
                                color: index == selectedIndex ? palette.ink : palette.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Novum wordmark, exactly as the brand has it: NOVUM with the eye inside
/// the V. This is the artwork itself (assets/branding/novum-logo.png), never a
/// redrawn or recoloured copy, so the letters and the eye stay as they are.
class NvLogo extends StatelessWidget {
  const NvLogo({
    super.key,
    this.width = 150,
    this.semanticLabel = 'Novum Eye',
    this.keyOutBackground = true,
  });

  final double width;
  final String? semanticLabel;

  /// The artwork is drawn on its own black field. On the app's dark screens
  /// that field would read as a black box sitting in the middle of the glow,
  /// so it is made transparent from each pixel's brightness. Only the alpha
  /// changes: the letters keep their own colours.
  final bool keyOutBackground;

  /// The artwork is 126x31; keeping the ratio keeps the letters undistorted.
  static const double _aspectRatio = 126 / 31;

  static const ColorFilter _dropBlackField = ColorFilter.matrix(<double>[
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0.6, 0.6, 0.6, 0, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/branding/novum-logo.png',
      width: width,
      height: width / _aspectRatio,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: semanticLabel,
    );
    if (!keyOutBackground) {
      return image;
    }
    return ColorFiltered(colorFilter: _dropBlackField, child: image);
  }
}

/// The Novum mark: two lenses, a bridge and two temples, drawn with one stroke.
class NvGlassesMark extends StatelessWidget {
  const NvGlassesMark({super.key, this.size = 120, this.stroke = 2.4, this.color});

  final double size;
  final double stroke;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    return SizedBox(
      width: size,
      height: size * 0.62,
      child: CustomPaint(
        painter: _GlassesPainter(color: color ?? palette.ink, stroke: stroke),
      ),
    );
  }
}

class _GlassesPainter extends CustomPainter {
  _GlassesPainter({required this.color, required this.stroke});

  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final lensWidth = size.width * 0.40;
    final lensHeight = size.height * 0.72;
    final top = size.height * 0.14;
    final left = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.02, top, lensWidth, lensHeight),
      Radius.circular(size.height * 0.30),
    );
    final right = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.58, top, lensWidth, lensHeight),
      Radius.circular(size.height * 0.30),
    );
    canvas.drawRRect(left, paint);
    canvas.drawRRect(right, paint);

    // Bridge.
    final bridge = Path()
      ..moveTo(size.width * 0.42, top + lensHeight * 0.34)
      ..quadraticBezierTo(
        size.width * 0.50,
        top + lensHeight * 0.14,
        size.width * 0.58,
        top + lensHeight * 0.34,
      );
    canvas.drawPath(bridge, paint);
  }

  @override
  bool shouldRepaint(_GlassesPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.stroke != stroke;
}

/// A soft light behind the mark, so the product sits in the middle of the page
/// instead of on top of it.
class NvGlow extends StatelessWidget {
  const NvGlow({super.key, required this.child, this.size = 280, this.opacity = 1});

  final Widget child;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: <Color>[
                  palette.glow.withValues(alpha: palette.glow.a * opacity),
                  palette.glow.withValues(alpha: 0),
                ],
                stops: const <double>[0, 1],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// A circular battery gauge: the arc is the charge, the middle is the number.
class NvBatteryRing extends StatelessWidget {
  const NvBatteryRing({
    super.key,
    required this.percent,
    required this.charging,
    this.size = 92,
  });

  final int percent;
  final bool charging;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final value = (percent.clamp(0, 100)) / 100;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, animated, _) => CustomPaint(
          painter: _RingPainter(
            progress: animated,
            track: palette.hairline,
            color: charging ? palette.accent : palette.ink,
            stroke: 6,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '$percent%',
                  style: text.titleLarge?.copyWith(fontSize: 20, letterSpacing: -0.4),
                ),
                if (charging)
                  Icon(Icons.bolt_rounded, size: 14, color: palette.accent)
                else
                  Text(
                    'battery',
                    style: text.labelSmall?.copyWith(fontSize: 10, letterSpacing: 0.2),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.track,
    required this.color,
    required this.stroke,
  });

  final double progress;
  final Color track;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    final valuePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress.clamp(0, 1), false, valuePaint);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color || oldDelegate.track != track;
}

/// The app's name and one line about the page, at the top of a screen.
class NvScreenHeader extends StatelessWidget {
  const NvScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: text.displaySmall),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  style: text.bodyMedium?.copyWith(color: palette.inkMuted),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
