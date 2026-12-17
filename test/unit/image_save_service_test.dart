import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobili/services/api/bili_http_client.dart';
import 'package:mobili/services/storage/image_save_service.dart';

class _ImageAdapter implements HttpClientAdapter {
  _ImageAdapter(this.contentType);

  final String contentType;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromBytes(
      [137, 80, 78, 71],
      200,
      headers: {
        Headers.contentTypeHeader: [contentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.mobili.app.mobili/image_saver');
  final dio = BiliHttpClient().dio;
  late HttpClientAdapter originalAdapter;

  setUp(() {
    originalAdapter = dio.httpClientAdapter;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    dio.httpClientAdapter = originalAdapter;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'saveImage downloads the real image and passes its bytes to Android',
    () async {
      final adapter = _ImageAdapter('image/png');
      dio.httpClientAdapter = adapter;
      Map<Object?, Object?>? nativeArgs;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'saveImage');
            nativeArgs = Map<Object?, Object?>.from(call.arguments as Map);
            return 'content://media/external/images/media/42';
          });

      final result = await ImageSaveService().saveImage(
        'https://i0.hdslb.com/bfs/archive/photo.png?token=abc',
      );

      expect(adapter.lastRequest?.responseType, ResponseType.bytes);
      expect(nativeArgs?['fileName'], startsWith('mobili_'));
      expect(nativeArgs?['fileName'], endsWith('.png'));
      expect(nativeArgs?['bytes'], [137, 80, 78, 71]);
      expect(result.savedToGallery, isTrue);
      expect(result.displayLocation, contains('Pictures/MoBili'));
    },
  );

  test(
    'saveImage rejects an HTML error page instead of saving it as an image',
    () async {
      dio.httpClientAdapter = _ImageAdapter('text/html');
      var nativeCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            nativeCalls++;
            return null;
          });

      await expectLater(
        ImageSaveService().saveImage('https://example.com/not-an-image'),
        throwsA(isA<FormatException>()),
      );
      expect(nativeCalls, 0);
    },
  );
}
