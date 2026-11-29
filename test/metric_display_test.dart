import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:globalspeed_mobile/app.dart';
import 'package:globalspeed_mobile/app_state.dart';
import 'package:globalspeed_mobile/core/node.dart';
import 'package:globalspeed_mobile/data/link_service.dart';
import 'package:globalspeed_mobile/engine/models.dart';
import 'package:globalspeed_mobile/ui/pages/diagnostics_page.dart';
import 'package:globalspeed_mobile/ui/pages/history_page.dart';
import 'package:globalspeed_mobile/ui/pages/speed_page.dart';
import 'package:globalspeed_mobile/ui/result_sheet.dart';
import 'package:globalspeed_mobile/ui/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ping = PingStat(avg: 1234.5, jitter: 987.6, loss: 100);

class _DiagnosticState extends Fake implements AppState {
  @override
  final live = LiveTest();
  @override
  final link = const LinkInfo();
  @override
  final netInfo = const NetInfo();
  @override
  String get effectiveOper => '';
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
  @override
  Future<PingStat> diagPing(String host, int port, {int count = 5}) async =>
      _ping;
}

void _smallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  testWidgets('360dp 大字体下，诊断三格完整显示并可长按、读屏', (tester) async {
    _smallScreen(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      AppScope(
        state: _DiagnosticState(),
        child: const MaterialApp(home: Scaffold(body: DiagnosticsPage())),
      ),
    );
    final start = find.text('开始测量');
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();

    expect(find.byType(StatTile), findsNWidgets(3));
    expect(tester.widget<Text>(find.text('1234.5')).overflow, isNull);
    final average = find.bySemanticsLabel('平均 1234.5 ms');
    expect(average, findsOneWidget);
    final text = find.text('1234.5');
    await tester.ensureVisible(text);
    await tester.longPress(text);
    await tester.pumpAndSettle();
    expect(find.text('平均 1234.5 ms'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('360dp 大字体下，首页和结果小指标可长按，速率跟随设置', (tester) async {
    _smallScreen(tester);
    SharedPreferences.setMockInitialValues({
      'app_settings_v1':
          '{"permissionsAsked":true,"autoCheckUpdate":false,"schema":3}',
    });
    final state = (await tester.runAsync(AppState.create))!;
    addTearDown(state.dispose);
    final record = TestRecord(
      id: 'display-units',
      ts: 1732471200,
      node: Node.fromJson({'hostname': '测试节点'}),
      ping: _ping,
      down: const SpeedPhase(avg: 100, max: 160),
      up: const SpeedPhase(avg: 40, max: 80),
      dnsMs: 1,
      score: 80,
      grade: '良好',
      uuid: '',
      net: '2001:0db8:0000:0000:0000:0000:0000:0001',
    );
    state.live
      ..ping = _ping
      ..downResult = record.down
      ..upResult = record.up;
    state.history = [record];

    await tester.pumpWidget(GlobalSpeedApp(state: state));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('100.0'), findsWidgets);
    final homeJitter = find.descendant(
      of: find.byType(SpeedPage),
      matching: find.text('987.6 ms'),
    );
    await tester.longPress(homeJitter);
    await tester.pumpAndSettle();
    expect(find.text('抖动 987.6 ms'), findsOneWidget);
    Tooltip.dismissAllToolTips();
    await tester.pumpAndSettle();

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    final unit = find.widgetWithText(SwitchListTile, '速率单位');
    await tester.ensureVisible(unit);
    await tester.tap(unit);
    await tester.pumpAndSettle();
    expect(state.settings.speedInMBps, isTrue);
    await tester.tap(find.text('测速'));
    await tester.pumpAndSettle();
    expect(find.text('12.5'), findsWidgets);
    expect(find.text('MB/s'), findsWidgets);

    final context = tester.element(find.byType(SpeedPage));
    showResultSheet(context, record);
    await tester.pumpAndSettle();
    final sheet = find.byType(ResultSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('12.5')),
      findsOneWidget,
    );
    final peak = find.text('20.0 MB/s');
    await tester.ensureVisible(peak);
    await tester.longPress(peak);
    await tester.pumpAndSettle();
    expect(find.text('峰值下行 20.0 MB/s'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Tooltip.dismissAllToolTips();
    Navigator.of(tester.element(sheet)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('记录'));
    await tester.pumpAndSettle();
    expect(find.text(' MB/s'), findsNWidgets(2));
    await tester.tap(find.text('测试节点'));
    await tester.pumpAndSettle();
    expect(find.byType(RecordDetailPage), findsOneWidget);
    expect(find.text('峰值 20.0 MB/s'), findsOneWidget);
    final csv = await tester.runAsync(() async {
      final file = File(await state.exportHistory());
      try {
        return await file.readAsString();
      } finally {
        await file.delete();
      }
    });
    expect(
      csv,
      contains('down_avg_mbps,down_max_mbps,up_avg_mbps,up_max_mbps'),
    );
    expect(csv, contains(',100.00,160.00,40.00,80.00,'));

    Navigator.of(tester.element(find.byType(RecordDetailPage))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(unit);
    await tester.tap(unit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('测速'));
    await tester.pumpAndSettle();
    expect(find.text('100.0'), findsWidgets);
    expect(find.text('Mbps'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
