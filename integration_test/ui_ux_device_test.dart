import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobili/models/dynamic_model.dart';
import 'package:mobili/models/video_model.dart';
import 'package:mobili/screens/video/widgets/video_part_grid.dart';
import 'package:mobili/services/api/video_api_service.dart';
import 'package:mobili/theme/app_theme.dart';
import 'package:mobili/widgets/image_viewer.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('分 P 在模拟器正常字体与 1.4x 字体下均不溢出', (tester) async {
    final dispatcher = tester.platformDispatcher;
    dispatcher.textScaleFactorTestValue = 1.0;
    addTearDown(dispatcher.clearTextScaleFactorTestValue);

    final pages = List.generate(
      6,
      (index) => VideoPage(
        cid: 1000 + index,
        page: index + 1,
        from: 'vupload',
        part: index == 0 ? 'Flutter课程导学' : 'Day1-0$index.安装Dart基础学习环境',
        duration: 437,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: VideoPartGrid(
                pages: pages,
                selectedIndex: 0,
                bvid: 'BVintegration',
                shrinkWrap: true,
                crossAxisCount: 3,
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(VideoPartTile), findsNWidgets(6));
    expect(tester.takeException(), isNull);

    dispatcher.textScaleFactorTestValue = 1.4;
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(VideoPartTile), findsNWidgets(6));
    expect(tester.takeException(), isNull);
    await binding.convertFlutterSurfaceToImage();
    await tester.pump();
    await binding.takeScreenshot('video_part_grid_fixed_1_4x');
  });

  testWidgets('图片查看器通过 Android MediaStore 保存真实图片', (tester) async {
    final videos = await VideoApiService().getPopularVideos(ps: 1);
    expect(videos, isNotEmpty);
    expect(videos.first.pic, startsWith('http'));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: ImageViewer(pictures: [DynamicPicture(url: videos.first.pic)]),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await binding.convertFlutterSurfaceToImage();
    await tester.pump();
    await binding.takeScreenshot('image_viewer_fixed');

    await tester.tap(find.byTooltip('图片操作'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('保存图片'));

    var saved = false;
    for (var attempt = 0; attempt < 30; attempt++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (find.text('图片已保存到系统相册/Pictures/MoBili').evaluate().isNotEmpty) {
        saved = true;
        break;
      }
    }

    expect(saved, isTrue, reason: '原生相册保存应在 15 秒内完成');
    expect(tester.takeException(), isNull);
  });
}
