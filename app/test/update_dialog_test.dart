import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piaojia/data/store.dart';
import 'package:piaojia/data/updater.dart';
import 'package:piaojia/data/version.dart';
import 'package:piaojia/ui/theme.dart';
import 'package:piaojia/ui/update_dialog.dart';

void main() {
  Future<void> pumpDialog(WidgetTester tester, AppState state, UpdateInfo info) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showUpdateDialog(context, state, info),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  const newer = UpdateInfo(
    version: '9.9.9',
    notes: '· 修了点东西\n· 又快了一点',
    pageUrl: 'https://example.com/release',
    apkUrl: 'https://example.com/app.apk',
  );

  testWidgets('发现新版：显示版本号与更新说明，可下载', (tester) async {
    final state = AppState();
    await pumpDialog(tester, state, newer);
    expect(find.text('有新版本 9.9.9'), findsOneWidget);
    expect(find.textContaining('修了点东西'), findsOneWidget);
    expect(find.text('去下载'), findsOneWidget);
    expect(find.text('稍后再说'), findsOneWidget);
  });

  testWidgets('点「稍后再说」后不再自动提示同一版本', (tester) async {
    final state = AppState();
    state.debugSetUpdate(newer);
    expect(state.pendingUpdate, isNotNull);
    await pumpDialog(tester, state, newer);
    await tester.tap(find.text('稍后再说'));
    await tester.pumpAndSettle();
    expect(state.pendingUpdate, isNull);
  });

  testWidgets('已是最新：不展示更新说明，也没有下载按钮', (tester) async {
    final state = AppState();
    await pumpDialog(
      tester,
      state,
      const UpdateInfo(version: kAppVersionFallback, notes: '不该出现', pageUrl: 'https://example.com'),
    );
    expect(find.text('已经是最新版本'), findsOneWidget);
    expect(find.textContaining('不该出现'), findsNothing);
    expect(find.text('去下载'), findsNothing);
    expect(find.text('知道了'), findsOneWidget);
  });

  test('副标题反映检查状态', () {
    final state = AppState();
    expect(updateSubtitle(state), contains(kAppVersionFallback));
  });
}
