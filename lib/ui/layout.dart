/// 响应式布局断点、平台判断与自适应弹窗工具。
///
/// 断点参考 Material 3 Adaptive：
/// - compact (< 680)：手机竖屏，底部悬浮胶囊导航、单列布局
/// - medium (680..1039)：平板竖屏 / 折叠屏 / 手机横屏 / 窄桌面窗，左侧精简导航栏 + 双栏仪表盘
/// - expanded (>= 1040)：桌面端 / 平板横屏，左侧展开导航栏 + 多栏工作台
library;

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

enum ScreenClass { compact, medium, expanded }

class AppBreakpoints {
  AppBreakpoints._();

  static const double medium = 680;
  static const double expanded = 1040;
  static const double maxContentWidth = 1160;

  static ScreenClass ofWidth(double width) {
    if (width >= expanded) return ScreenClass.expanded;
    if (width >= medium) return ScreenClass.medium;
    return ScreenClass.compact;
  }
}

class AppPlatform {
  AppPlatform._();

  static bool get isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  static bool get isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  static bool get isIOS => !kIsWeb && Platform.isIOS;

  static bool get isWindows => !kIsWeb && Platform.isWindows;

  static bool get isMacOS => !kIsWeb && Platform.isMacOS;

  static bool get isLinux => !kIsWeb && Platform.isLinux;

  static String get defaultModel {
    if (kIsWeb) return 'Web';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isLinux) return 'Linux';
    if (Platform.isIOS) return 'iOS';
    return 'Android';
  }

  static String get editionLabel {
    if (kIsWeb) return '网页版';
    if (Platform.isWindows) return 'Windows 版';
    if (Platform.isMacOS) return 'macOS 版';
    if (Platform.isLinux) return 'Linux 版';
    if (Platform.isIOS) return 'iOS 版';
    return 'Android 版';
  }
}

extension LayoutContextX on BuildContext {
  Size get viewportSize => MediaQuery.sizeOf(this);

  ScreenClass get screenClass => AppBreakpoints.ofWidth(viewportSize.width);

  bool get isCompact => screenClass == ScreenClass.compact;

  bool get isMedium => screenClass == ScreenClass.medium;

  bool get isExpanded => screenClass == ScreenClass.expanded;

  /// 平板 / 桌面 / 横屏大窗使用左侧导航栏
  bool get useSideNav => viewportSize.width >= AppBreakpoints.medium;

  bool get isLandscape => viewportSize.width > viewportSize.height;
}

/// 窄屏走底部抽屉（ModalBottomSheet），宽屏/桌面走居中圆角弹窗（Dialog）。
Future<T?> showAdaptiveModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxDialogWidth = 500,
  bool showDragHandle = true,
}) {
  if (!context.useSideNav) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: showDragHandle,
      builder: builder,
    );
  }

  final scheme = Theme.of(context).colorScheme;
  return showDialog<T>(
    context: context,
    builder: (dialogContext) {
      final media = MediaQuery.of(dialogContext);
      return Dialog(
        backgroundColor: scheme.surfaceContainerLow,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxDialogWidth,
            maxHeight: media.size.height * 0.88,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: builder(dialogContext),
          ),
        ),
      );
    },
  );
}
