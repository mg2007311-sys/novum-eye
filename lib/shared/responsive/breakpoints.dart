import 'package:flutter/widgets.dart';

/// The app is built once and runs on a phone, a tablet, a laptop and a desktop.
/// Three width classes cover all of them; every screen composes from the same
/// data and only changes its layout.
enum WindowClass { compact, medium, expanded }

class Breakpoints {
  const Breakpoints._();

  static const double medium = 600;
  static const double expanded = 1024;
  static const double maxContentWidth = 1180;

  static WindowClass of(BuildContext context) => fromWidth(MediaQuery.sizeOf(context).width);

  static WindowClass fromWidth(double width) {
    if (width < medium) {
      return WindowClass.compact;
    }
    if (width < expanded) {
      return WindowClass.medium;
    }
    return WindowClass.expanded;
  }

  static bool isCompact(BuildContext context) => of(context) == WindowClass.compact;
}
