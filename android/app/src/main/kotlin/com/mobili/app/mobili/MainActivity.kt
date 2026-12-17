package com.mobili.app.mobili

import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val imageSaveExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            IMAGE_SAVER_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveImage" -> saveImage(call, result)
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        imageSaveExecutor.shutdown()
        super.onDestroy()
    }

    private fun saveImage(call: MethodCall, result: MethodChannel.Result) {
        val arguments = call.arguments as? Map<*, *>
        val bytes = arguments?.get("bytes") as? ByteArray
        val requestedFileName = arguments?.get("fileName") as? String
        val mimeType = (arguments?.get("mimeType") as? String)?.trim()
        if (bytes == null || bytes.isEmpty() || requestedFileName.isNullOrBlank() || mimeType.isNullOrEmpty()) {
            result.error("INVALID_ARGUMENTS", "保存图片需要非空的 bytes、fileName 和 mimeType", null)
            return
        }

        // 同时处理两种路径分隔符，只保留文件名，避免路径穿越写入其他目录。
        val fileName = requestedFileName.substringAfterLast('/').substringAfterLast('\\')
        if (fileName.isBlank() || fileName == "." || fileName == "..") {
            result.error("INVALID_ARGUMENTS", "fileName 必须包含有效的文件名", null)
            return
        }

        // 字节已由 Flutter 下载完成，这里只在后台线程落盘，不发起网络请求。
        imageSaveExecutor.execute {
            try {
                val location = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveToMediaStore(bytes, fileName, mimeType)
                } else {
                    saveToAppPictures(bytes, fileName)
                }
                mainHandler.post { result.success(location) }
            } catch (exception: Exception) {
                val message = exception.localizedMessage ?: exception.javaClass.simpleName
                mainHandler.post {
                    result.error("SAVE_IMAGE_FAILED", "保存图片失败：$message", null)
                }
            }
        }
    }

    private fun saveToMediaStore(bytes: ByteArray, fileName: String, mimeType: String): String {
        val resolver = contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Images.Media.MIME_TYPE, mimeType)
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                "${Environment.DIRECTORY_PICTURES}/$PICTURES_DIRECTORY",
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Images.Media.getContentUri(
            MediaStore.VOLUME_EXTERNAL_PRIMARY,
        )
        val imageUri = resolver.insert(collection, values)
            ?: throw IOException("无法创建相册图片记录")

        try {
            // Android 10+ 无需存储权限，但写入期间必须保持 IS_PENDING，完成后再对相册公开。
            val output = resolver.openOutputStream(imageUri, "w")
                ?: throw IOException("无法打开相册图片输出流")
            output.use {
                it.write(bytes)
                it.flush()
            }
            val publishValues = ContentValues().apply {
                put(MediaStore.Images.Media.IS_PENDING, 0)
            }
            if (resolver.update(imageUri, publishValues, null, null) <= 0) {
                throw IOException("无法发布相册图片")
            }
        } catch (exception: Exception) {
            // 写入失败时清理未发布记录，避免相册长期残留不可见的 pending 项。
            runCatching { resolver.delete(imageUri, null, null) }
            throw exception
        }
        return imageUri.toString()
    }

    private fun saveToAppPictures(bytes: ByteArray, fileName: String): String {
        // Android 9 及以下写入应用专属目录，不需要也不应申请存储权限。
        val picturesRoot = getExternalFilesDir(Environment.DIRECTORY_PICTURES)
            ?: throw IOException("应用图片目录不可用")
        val targetDirectory = File(picturesRoot, PICTURES_DIRECTORY)
        if (!targetDirectory.isDirectory && !targetDirectory.mkdirs()) {
            throw IOException("无法创建应用图片目录")
        }
        val targetFile = File(targetDirectory, fileName)
        FileOutputStream(targetFile).use {
            it.write(bytes)
            it.flush()
        }
        return targetFile.absolutePath
    }

    companion object {
        private const val IMAGE_SAVER_CHANNEL = "com.mobili.app.mobili/image_saver"
        private const val PICTURES_DIRECTORY = "MoBili"
    }
}
