import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobili/models/search_model.dart';
import 'package:mobili/providers/search_provider.dart';
import 'package:mobili/screens/search/search_screen.dart';
import 'package:mobili/services/api/search_api_service.dart';
import 'package:mobili/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSearchApiService implements SearchApiService {
  @override
  Future<List<SearchHotItem>> getHotSearch({int limit = 10}) async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    'Unexpected search API call: ${invocation.memberName}',
  );
}

Future<SearchProvider> _pumpSearch(
  WidgetTester tester, {
  Size surface = const Size(800, 900),
}) async {
  await tester.binding.setSurfaceSize(surface);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'search_history': ['旧搜索', '另一条历史'],
  });
  final provider = SearchProvider(searchApiService: _FakeSearchApiService());
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.lightTheme(),
        home: const SearchScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return provider;
}

Future<void> _drainToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 9));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _settleShort(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('wide search keeps history aligned to the top', (tester) async {
    await _pumpSearch(tester, surface: const Size(1440, 900));

    expect(find.text('搜索历史'), findsOneWidget);
    expect(tester.getTopLeft(find.text('搜索历史')).dy, lessThan(180));
  });

  testWidgets('search clear control has a 48px hit target', (tester) async {
    final provider = await _pumpSearch(tester);

    await tester.enterText(find.byType(TextField), '测试');
    await tester.pump();

    final clear = find.byTooltip('清空搜索词');
    expect(clear, findsOneWidget);
    expect(tester.getSize(clear).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(clear).height, greaterThanOrEqualTo(48));
    provider.clearSuggestions();
    await tester.pump();
  });

  testWidgets('clear history asks first and undo restores the snapshot', (
    tester,
  ) async {
    final provider = await _pumpSearch(tester);

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await _settleShort(tester);
    expect(find.text('清空搜索历史？'), findsOneWidget);
    expect(provider.history, isNotEmpty);

    await tester.tap(find.widgetWithText(TextButton, '清空'));
    await _settleShort(tester);
    expect(provider.history, isEmpty);

    await tester.tap(find.text('撤销'));
    await tester.pump();
    expect(provider.history, ['旧搜索', '另一条历史']);
    await _drainToast(tester);
  });

  testWidgets('long-press deletion can be undone', (tester) async {
    final provider = await _pumpSearch(tester);

    await tester.longPress(find.text('旧搜索'));
    await _settleShort(tester);
    expect(provider.history, ['另一条历史']);

    await tester.tap(find.text('撤销'));
    await tester.pump();
    expect(provider.history, ['旧搜索', '另一条历史']);
    await _drainToast(tester);
  });
}
