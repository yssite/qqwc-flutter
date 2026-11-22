/// 宽屏 / 平板横屏 / 桌面端左侧导航栏：
/// - expanded (>= 1040)：220px 展开侧栏，含品牌标识、胶囊导航项、实时链路小卡与版本号
/// - medium (680..1039)：84px 精简导航轨，图标 + 紧凑标签
library;

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/link_service.dart';
import 'bottom_bar.dart';
import 'brand_mark.dart';

class AppSideRail extends StatelessWidget {
  const AppSideRail({
    super.key,
    required this.index,
    required this.items,
    required this.onTap,
    required this.extended,
  });

  final int index;
  final List<BottomBarItem> items;
  final ValueChanged<int> onTap;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final state = AppScope.of(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: extended ? 224 : 86,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.82),
        border: Border(
          right: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.32),
          ),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            extended ? 14 : 10,
            18,
            extended ? 14 : 10,
            16,
          ),
          child: Column(
            crossAxisAlignment:
                extended ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
            children: [
              // 顶部品牌区
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: extended ? 8 : 0,
                  vertical: 4,
                ),
                child: extended
                    ? Row(
                        children: [
                          const BrandMark(size: 34),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Flutter 网测',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  'CAICT 公开协议',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant
                                        .withValues(alpha: 0.78),
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : const BrandMark(size: 36),
              ),
              const SizedBox(height: 22),

              // 导航项
              for (var i = 0; i < items.length; i++) ...[
                _RailItem(
                  item: items[i],
                  selected: i == index,
                  extended: extended,
                  onTap: () => onTap(i),
                ),
                const SizedBox(height: 6),
              ],

              const Spacer(),

              // 底部网络状态小卡（仅展开态显示完整信息）
              if (extended)
                _SideLinkFooter(
                  link: state.link,
                  carrier: state.effectiveOper,
                  version: state.version.name,
                  onTap: () => onTap(2),
                )
              else if (state.version.name.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'v${state.version.name}',
                    style: text.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                      fontSize: 10,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatefulWidget {
  const _RailItem({
    required this.item,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final BottomBarItem item;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final selected = widget.selected;
    final color = selected
        ? scheme.primary
        : (_hovered
            ? scheme.onSurface
            : scheme.onSurfaceVariant.withValues(alpha: 0.88));
    final bg = selected
        ? scheme.primary.withValues(alpha: 0.14)
        : (_hovered
            ? scheme.surfaceContainerHigh.withValues(alpha: 0.72)
            : Colors.transparent);

    return Semantics(
      button: true,
      selected: selected,
      label: widget.item.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: widget.extended
                ? const EdgeInsets.symmetric(horizontal: 14, vertical: 11)
                : const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(18),
              border: selected
                  ? Border.all(color: scheme.primary.withValues(alpha: 0.24))
                  : Border.all(color: Colors.transparent),
            ),
            child: widget.extended
                ? Row(
                    children: [
                      Icon(
                        selected ? widget.item.activeIcon : widget.item.icon,
                        size: 20,
                        color: color,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelLarge?.copyWith(
                            color: color,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        selected ? widget.item.activeIcon : widget.item.icon,
                        size: 21,
                        color: color,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.item.label,
                        maxLines: 1,
                        style: text.labelSmall?.copyWith(
                          color: color,
                          fontSize: 11,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _SideLinkFooter extends StatelessWidget {
  const _SideLinkFooter({
    required this.link,
    required this.carrier,
    required this.version,
    required this.onTap,
  });

  final LinkInfo link;
  final String carrier;
  final String version;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final tag = link.tag;
    final label = [carrier, tag].where((e) => e.isNotEmpty).join(' · ');
    final shown = label.isEmpty ? '识别网络…' : label;

    final icon = switch (link.kind) {
      LinkKind.wifi => Icons.wifi_rounded,
      LinkKind.cellular => Icons.signal_cellular_alt_rounded,
      LinkKind.ethernet => Icons.settings_ethernet_rounded,
      LinkKind.vpn => Icons.vpn_key_rounded,
      _ => Icons.language_rounded,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: scheme.surfaceContainerHigh.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(icon, size: 15, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      shown,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelMedium?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (version.isNotEmpty) ...[
          const SizedBox(height: 10),
          Center(
            child: Text(
              'v$version',
              style: text.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
