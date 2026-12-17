import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../api/bili_http_client.dart';

class ImageSaveResult {
  const ImageSaveResult({
    required this.location,
    required this.displayLocation,
    required this.savedToGallery,
  });

  final String location;
  final String displayLocation;
  final bool savedToGallery;
}

/// 下载图片并保存到系统相册；桌面端保存到下载目录。
class ImageSaveService {
  static final ImageSaveService _instance = ImageSaveService._internal();
  factory ImageSaveService() => _instance;
  ImageSaveService._internal();

  static const _channel = MethodChannel('com.mobili.app.mobili/image_saver');

  Future<ImageSaveResult> saveImage(String sourceUrl) async {
    if (kIsWeb) {
      throw UnsupportedError('Web 端请使用浏览器保存图片');
    }

    final url = _normalizeUrl(sourceUrl);
    final response = await BiliHttpClient().dio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        headers: const {'Accept': 'image/avif,image/webp,image/*,*/*;q=0.8'},
      ),
    );
    final data = response.data;
    if (data == null || data.isEmpty) {
      throw const FormatException('图片响应为空');
    }

    final contentType = response.headers
        .value(Headers.contentTypeHeader)
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (contentType != null &&
        !contentType.startsWith('image/') &&
        contentType != 'application/octet-stream') {
      throw FormatException('图片响应类型无效: $contentType');
    }

    final bytes = Uint8List.fromList(data);
    final extension = _extensionFor(contentType, url);
    final mimeType = _mimeTypeFor(contentType, extension);
    final fileName =
        'mobili_${DateTime.now().millisecondsSinceEpoch}.$extension';

    if (defaultTargetPlatform == TargetPlatform.android) {
      final location = await _channel.invokeMethod<String>('saveImage', {
        'bytes': bytes,
        'fileName': fileName,
        'mimeType': mimeType,
      });
      if (location == null || location.isEmpty) {
        throw PlatformException(code: 'EMPTY_RESULT', message: '保存位置为空');
      }
      final savedToGallery = location.startsWith('content://');
      return ImageSaveResult(
        location: location,
        displayLocation: savedToGallery
            ? '系统相册/Pictures/MoBili'
            : '应用图片目录/MoBili',
        savedToGallery: savedToGallery,
      );
    }

    // path_provider 在桌面端优先返回真实下载目录；不支持时退回应用文档目录。
    var savedToDownloads = true;
    var baseDirectory = await getDownloadsDirectory();
    if (baseDirectory == null) {
      baseDirectory = await getApplicationDocumentsDirectory();
      savedToDownloads = false;
    }
    final directory = Directory('${baseDirectory.path}/MoBili');
    await directory.create(recursive: true);
    final file = File('${directory.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return ImageSaveResult(
      location: file.path,
      displayLocation: savedToDownloads ? '下载目录/MoBili' : '应用文档/MoBili',
      savedToGallery: false,
    );
  }

  String _normalizeUrl(String sourceUrl) {
    var url = sourceUrl.trim();
    if (url.startsWith('//')) url = 'https:$url';
    if (url.startsWith('http://')) {
      url = url.replaceFirst('http://', 'https://');
    }
    if (url.contains('.avif')) url = url.replaceAll('.avif', '.webp');
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.isAbsolute || uri.scheme != 'https') {
      throw const FormatException('图片地址无效');
    }
    return uri.toString();
  }

  String _extensionFor(String? contentType, String url) {
    switch (contentType) {
      case 'image/png':
        return 'png';
      case 'image/gif':
        return 'gif';
      case 'image/webp':
        return 'webp';
      case 'image/avif':
        return 'avif';
      case 'image/bmp':
        return 'bmp';
      case 'image/jpeg':
        return 'jpg';
    }
    final path = Uri.parse(url).path.toLowerCase();
    final match = RegExp(r'\.(jpe?g|png|gif|webp|avif|bmp)(?:$|@)')
        .firstMatch(path);
    final extension = match?.group(1);
    return extension == 'jpeg' ? 'jpg' : (extension ?? 'jpg');
  }

  String _mimeTypeFor(String? contentType, String extension) {
    if (contentType != null && contentType.startsWith('image/')) {
      return contentType;
    }
    switch (extension) {
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      case 'avif':
        return 'image/avif';
      case 'bmp':
        return 'image/bmp';
      default:
        return 'image/jpeg';
    }
  }
}
