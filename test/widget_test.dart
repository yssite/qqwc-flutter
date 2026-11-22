import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:globalspeed_mobile/app.dart';
import 'package:globalspeed_mobile/app_state.dart';
import 'package:globalspeed_mobile/ui/layout.dart';
import 'package:globalspeed_mobile/ui/widgets/bottom_bar.dart';
import 'package:globalspeed_mobile/ui/widgets/side_rail.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _createState(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({
    'app_settings_v1':
        '{"permissionsAsked":true,"autoCheckUpdate":false,"schema":3}',
  });
  final state = await tester.runAsync(AppState.create);
  return state!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('响应式断点', () {
    test('断点分类正确', () {
      expect(AppBreakpoints.ofWidth(390), ScreenClass.compact);
      expect(AppBreakpoints.ofWidth(679), ScreenClass.compact);
      expect(AppBreakpoints.ofWidth(680), ScreenClass.medium);
      expect(AppBreakpoints.ofWidth(1039), ScreenClass.medium);
      expect(AppBreakpoints.ofWidth(1040), ScreenClass.expanded);
      expect(AppBreakpoints.ofWidth(1440), ScreenClass.expanded);
    });
  });

  group('多端响应式界面渲染', () {
    testWidgets('手机竖屏 (390x844) 显示底部导航栏', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final state = await _createState(tester);
      addTearDown(state.dispose);

      await tester.pumpWidget(GlobalSpeedApp(state: state));
      await tester.pump(const Duration(seconds: 3));

      expect(find.byType(AppBottomBar), findsOneWidget);
      expect(find.byType(AppSideRail), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('平板横屏 (880x640) 切换为精简左侧导航栏并双栏展示', (tester) async {
      tester.view.physicalSize = const Size(880, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final state = await _createState(tester);
      addTearDown(state.dispose);

      await tester.pumpWidget(GlobalSpeedApp(state: state));
      await tester.pump(const Duration(seconds: 3));

      expect(find.byType(AppSideRail), findsOneWidget);
      expect(find.byType(AppBottomBar), findsNothing);
      final rail = tester.widget<AppSideRail>(find.byType(AppSideRail));
      expect(rail.extended, isFalse);
      expect(find.text('实时速率曲线'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('桌面端宽屏 (1280x800) 展开侧栏并正常切换所有页面', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final state = await _createState(tester);
      addTearDown(state.dispose);

      await tester.pumpWidget(GlobalSpeedApp(state: state));
      await tester.pump(const Duration(seconds: 3));

      final rail = tester.widget<AppSideRail>(find.byType(AppSideRail));
      expect(rail.extended, isTrue);
      expect(find.text('网络测速'), findsOneWidget);

      // 依次切换「记录 / 诊断 / 节点 / 设置」，确认无布局溢出
      for (final label in const ['记录', '诊断', '节点', '设置']) {
        await tester.tap(
          find.descendant(
            of: find.byType(AppSideRail),
            matching: find.text(label),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull, reason: '切换到 $label 页面不应异常');
      }
    });
  });
}
