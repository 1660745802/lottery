import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piaojia/data/store.dart';
import 'package:piaojia/ui/settings_page.dart';
import 'package:piaojia/ui/theme.dart';

void main() {
  // 设置页既可能是底部 Tab（外层已有货底色），也可能从票夹右上角 push 成独立路由。
  // 独立路由下如果自己是透明背景，转场结束后上一路由不再绘制，就会露出黑底。
  for (final brightness in Brightness.values) {
    testWidgets('设置页作为独立路由时自带背景色（$brightness）', (tester) async {
      final state = AppState();
      final theme = buildTheme(brightness);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => SettingsPage(state: state)),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
      expect(scaffold.backgroundColor, Palette.of(brightness).bg);
    });
  }
}
