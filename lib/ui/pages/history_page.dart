import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../app.dart';
import '../../app_state.dart';
import '../../data/updater.dart';
import '../../engine/models.dart';
import '../../theme/app_theme.dart';
import '../layout.dart';
import '../result_sheet.dart';
import '../speed_format.dart';
import '../widgets/bottom_bar.dart';
import '../widgets/common.dart';
import '../widgets/net_tag.dart';
import '../widgets/score_ring.dart';
import '../widgets/sparkline.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final records = state.history;
    final speedInMBps = state.settings.speedInMBps;

    TestRecord? selected;
    if (records.isNotEmpty) {
      selected = records.firstWhere(
        (r) => r.id == _selectedId,
        orElse: () => records.first,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final split = constraints.maxWidth >= 860;
        final hPad = context.isExpanded ? 32.0 : 20.0;

        final actions = split
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.tonalIcon(
                    onPressed:
                        records.isEmpty ? null : () => _export(context, state),
                    icon: const Icon(Icons.download_rounded, size: 17),
                    label: const Text('导出 CSV'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: const StadiumBorder(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed:
                        records.isEmpty ? null : () => _clear(context, state),
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text('清空'),
                  ),
                ],
              )
            : PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz_rounded),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                onSelected: (value) async {
                  if (value == 'export') {
                    await _export(context, state);
                  } else if (value == 'clear') {
                    await _clear(context, state);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'export', child: Text('导出 CSV')),
                  PopupMenuItem(value: 'clear', child: Text('清空记录')),
                ],
              );

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    split ? 8 : 0,
                    split ? hPad : 12,
                    0,
                  ),
                  child: PageHeader(
                    title: '测速记录',
                    subtitle: records.isEmpty
                        ? '还没有记录'
                        : '共 ${records.length} 条 · 仅保存在本机',
                    trailing: actions,
                  ),
                ),
                Expanded(
                  child: records.isEmpty
                      ? _EmptyState()
                      : split
                          ? Padding(
                              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 20),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // 左栏：记录列表
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 340,
                                      maxWidth: 430,
                                    ),
                                    child: ListView.separated(
                                      padding: const EdgeInsets.only(
                                        right: 6,
                                        bottom: 12,
                                      ),
                                      itemCount: records.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, index) {
                                        final record = records[index];
                                        final isSelected =
                                            selected?.id == record.id;
                                        return _HistoryTile(
                                          record: record,
                                          selected: isSelected,
                                          showDeleteButton: true,
                                          onTap: () => setState(
                                            () => _selectedId = record.id,
                                          ),
                                          onDelete: () =>
                                              state.deleteRecord(record.id),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 20),
                                  // 右栏：内联详情面板
                                  Expanded(
                                    child: selected == null
                                        ? const SizedBox.shrink()
                                        : _RecordDetailBody(
                                            record: selected,
                                            padding: const EdgeInsets.only(
                                              bottom: 24,
                                            ),
                                            showShareHeader: true,
                                          ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: EdgeInsets.fromLTRB(
                                hPad,
                                8,
                                hPad,
                                bottomBarInset(context) + 24,
                              ),
                              itemCount: records.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final record = records[index];
                                final down = formatSpeed(
                                  record.down.avg,
                                  speedInMBps,
                                );
                                final up = formatSpeed(
                                  record.up.avg,
                                  speedInMBps,
                                );
                                return Semantics(
                                  button: true,
                                  container: true,
                                  excludeSemantics: true,
                                  label:
                                      '${record.timeText}，${record.node.hostname}，'
                                      '下行 ${down.label}，'
                                      '上行 ${up.label}，'
                                      '评分 ${record.score} ${record.grade}',
                                  child: _HistoryTile(
                                    record: record,
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            RecordDetailPage(record: record),
                                      ),
                                    ),
                                    onDelete: () =>
                                        state.deleteRecord(record.id),
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _export(BuildContext context, AppState state) async {
    if (state.history.isEmpty) return;
    try {
      final path = await state.exportHistory();
      if (AppPlatform.isDesktop) {
        await Updater.openContainingFolder(path);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已导出 CSV：$path')),
          );
        }
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: 'text/csv')],
          text: 'Flutter 网测 · 历史记录',
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败：$e')),
        );
      }
    }
  }

  Future<void> _clear(BuildContext context, AppState state) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空全部记录？'),
        content: const Text('该操作不可撤销，导出的文件不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) await state.clearHistory();
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.insights_rounded,
                size: 36, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Text('还没有测速记录', style: text.titleMedium),
          const SizedBox(height: 6),
          Text(
            '完成一次测速后结果会自动保存在这里',
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.record,
    required this.onTap,
    required this.onDelete,
    this.selected = false,
    this.showDeleteButton = false,
  });

  final TestRecord record;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final bool selected;
  final bool showDeleteButton;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final palette = context.palette;

    final speedInMBps = AppScope.of(context).settings.speedInMBps;

    return Dismissible(
      key: ValueKey(record.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Icon(Icons.delete_outline_rounded, color: scheme.onErrorContainer),
      ),
      onDismissed: (_) => onDelete(),
      child: Pressable(
        onTap: onTap,
        scale: 0.985,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
          decoration: BoxDecoration(
            color: selected
                ? Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.12),
                    scheme.surfaceContainerLow,
                  )
                : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.55)
                  : scheme.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 56,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${record.score}',
                      style: text.headlineSmall?.copyWith(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        height: 1,
                        color: _scoreColor(record.score, scheme, palette),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      record.grade,
                      style: text.labelSmall?.copyWith(
                        color: _scoreColor(record.score, scheme, palette)
                            .withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 44,
                margin: const EdgeInsets.symmetric(horizontal: 14),
                color: scheme.outlineVariant.withValues(alpha: 0.4),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.node.hostname.isEmpty
                          ? record.node.hostip
                          : record.node.hostname,
                      style: text.titleMedium?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    // 时间 + 链路胶囊（运营商 / 制式频段），和详情页同一套信息
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            record.shortTimeText,
                            style: text.bodySmall?.copyWith(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 5,
                            runSpacing: 3,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // 节点名里已经带运营商（如「成都移动」）时不再重复显示
                              if (_showOper(record))
                                _MiniTag(
                                  icon: Icons.sim_card_outlined,
                                  label: _operOf(record),
                                ),
                              if (record.netTag.isNotEmpty)
                                _MiniTag(
                                  icon: netIconFor(record.netKind),
                                  label: record.netTag,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // 只保留上下行两项：延迟/抖动/丢包在详情页看，列表不再挤爆宽度
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _InlineMetric(
                          icon: Icons.south_rounded,
                          speed: formatSpeed(
                            record.down.avg,
                            speedInMBps,
                            compactMbps: true,
                          ),
                          color: palette.downloadGradient.first,
                        ),
                        _InlineMetric(
                          icon: Icons.north_rounded,
                          speed: formatSpeed(
                            record.up.avg,
                            speedInMBps,
                            compactMbps: true,
                          ),
                          color: palette.uploadGradient.first,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (showDeleteButton)
                IconButton(
                  tooltip: '删除记录',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                  onPressed: onDelete,
                )
              else
                Icon(Icons.chevron_right_rounded, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}

Color _scoreColor(int score, ColorScheme scheme, AppPalette palette) {
  if (score >= 90) return palette.success;
  if (score >= 75) return scheme.primary;
  if (score >= 55) return palette.warning;
  return scheme.error;
}

/// 是否需要在列表里单独显示运营商胶囊（节点名已含运营商时省略）
bool _showOper(TestRecord record) {
  final oper = _operOf(record);
  if (oper.isEmpty) return false;
  final name = record.node.hostname;
  return !name.contains(oper);
}

/// 记录里实际使用的运营商：优先测速当时的，其次节点归属
String _operOf(TestRecord record) =>
    record.oper.isNotEmpty ? record.oper : record.node.oper;

/// 列表里的紧凑链路胶囊（只有图标 + 短文本，和详情页同一套信息）
class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
          ),
        ],
      ),
    );
  }
}

class _InlineMetric extends StatelessWidget {
  const _InlineMetric({
    required this.icon,
    required this.speed,
    required this.color,
  });

  final IconData icon;
  final SpeedDisplay speed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          speed.text,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
        ),
        Text(
          ' ${speed.unit}',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class RecordDetailPage extends StatelessWidget {
  const RecordDetailPage({super.key, required this.record});

  final TestRecord record;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('测速详情'),
        actions: [
          IconButton(
            tooltip: '分享结果图',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => showResultSheet(context, record),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _RecordDetailBody(
            record: record,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          ),
        ),
      ),
    );
  }
}

class _RecordDetailBody extends StatelessWidget {
  const _RecordDetailBody({
    required this.record,
    required this.padding,
    this.showShareHeader = false,
  });

  final TestRecord record;
  final EdgeInsets padding;
  final bool showShareHeader;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final speedInMBps = AppScope.of(context).settings.speedInMBps;

    return ListView(
      padding: padding,
      children: [
        SectionCard(
          child: Row(
            children: [
              ScoreRing(
                score: record.score,
                grade: record.grade,
                size: 96,
                colors: palette.downloadGradient,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(record.timeText, style: text.titleMedium),
                        ),
                        if (showShareHeader)
                          FilledButton.tonalIcon(
                            onPressed: () => showResultSheet(context, record),
                            icon: const Icon(Icons.ios_share_rounded, size: 16),
                            label: Text(AppPlatform.isDesktop ? '结果图' : '分享'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              shape: const StadiumBorder(),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${record.node.hostname} · ${record.node.hostip}:${record.node.port}',
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (record.oper.isNotEmpty ||
                            record.node.oper.isNotEmpty)
                          StatusPill(
                            label: record.oper.isNotEmpty
                                ? record.oper
                                : record.node.oper,
                            filled: true,
                          ),
                        if (record.netTag.isNotEmpty)
                          NetTagPill(
                            tag: record.netTag,
                            kind: record.netKind,
                            filled: true,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SpeedDetailCard(
          label: '下行',
          phase: record.down,
          speedInMBps: speedInMBps,
          colors: palette.downloadGradient,
          emptyHint: '无采样数据',
        ),
        const SizedBox(height: 14),
        _SpeedDetailCard(
          label: '上行',
          phase: record.up,
          speedInMBps: speedInMBps,
          colors: palette.uploadGradient,
          emptyHint: '未测试上行',
        ),
        const SizedBox(height: 14),
        SectionCard(
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _DetailMetric(
                label: '延迟',
                value: '${record.ping.avg.toStringAsFixed(1)} ms',
              ),
              _DetailMetric(
                label: '抖动',
                value: '${record.ping.jitter.toStringAsFixed(1)} ms',
              ),
              _DetailMetric(
                label: '丢包',
                value: '${record.ping.loss.toStringAsFixed(0)} %',
              ),
              _DetailMetric(
                label: 'DNS',
                value: record.dnsMs > 0
                    ? '${record.dnsMs.toStringAsFixed(1)} ms'
                    : '--',
              ),
              _DetailMetric(
                label: '本机 IP',
                value: record.net.isEmpty ? '--' : record.net,
              ),
              _DetailMetric(
                label: '会话',
                value: record.uuid.isEmpty
                    ? '--'
                    : '${record.uuid.split('-').first}…',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpeedDetailCard extends StatelessWidget {
  const _SpeedDetailCard({
    required this.label,
    required this.phase,
    required this.speedInMBps,
    required this.colors,
    required this.emptyHint,
  });

  final String label;
  final SpeedPhase phase;
  final bool speedInMBps;
  final List<Color> colors;
  final String emptyHint;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final average = formatSpeed(phase.avg, speedInMBps);
    final peak = formatSpeed(phase.max, speedInMBps);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: text.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      average.text,
                      style: text.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.first,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(average.unit, style: text.labelSmall),
                  ],
                ),
              ),
              Text(
                '峰值 ${peak.label}',
                style: text.bodySmall?.copyWith(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Sparkline(
            samples: phase.samples,
            colors: colors,
            height: 100,
            emptyHint: emptyHint,
          ),
        ],
      ),
    );
  }
}

class _DetailMetric extends StatelessWidget {
  const _DetailMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(value, style: text.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          )),
        ],
      ),
    );
  }
}
