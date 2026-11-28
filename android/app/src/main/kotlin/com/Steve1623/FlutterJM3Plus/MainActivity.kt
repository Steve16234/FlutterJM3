package com.Steve1623.FlutterJM3Plus

import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class MainActivity : FlutterActivity() {
    private val channel = "flutterjm/storage"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "savePage" -> {
                            val bytes = call.argument<ByteArray>("bytes")
                                ?: error("missing bytes")
                            val rel = call.argument<String>("relative") ?: error("missing relative")
                            val show = call.argument<Boolean>("showInGallery") ?: false
                            val path = savePage(bytes, rel, show)
                            result.success(path)
                        }
                        "listPages" -> {
                            val rel = call.argument<String>("relative") ?: error("missing relative")
                            val dir = File(storageRoot(), rel)
                            val files = if (dir.exists()) dir.listFiles()?.filter { it.isFile }?.sortedBy { it.name }.orEmpty() else emptyList()
                            result.success(files.map { it.name })
                        }
                        "fileSize" -> {
                            val rel = call.argument<String>("relative") ?: error("missing relative")
                            val f = safeFile(rel)
                            result.success(if (f.exists()) f.length() else 0L)
                        }
                        "appendBytes" -> {
                            val rel = call.argument<String>("relative") ?: error("missing relative")
                            val bytes = call.argument<ByteArray>("bytes") ?: error("missing bytes")
                            appendBytes(rel, bytes)
                            result.success(true)
                        }
                        "deleteFile" -> {
                            val rel = call.argument<String>("relative") ?: error("missing relative")
                            val f = safeFile(rel)
                            if (f.exists()) f.delete()
                            result.success(true)
                        }
                        "moveFile" -> {
                            val from = call.argument<String>("from") ?: error("missing from")
                            val to = call.argument<String>("to") ?: error("missing to")
                            val src = safeFile(from)
                            val dst = safeFile(to)
                            dst.parentFile?.mkdirs()
                            if (dst.exists()) dst.delete()
                            result.success(src.renameTo(dst))
                        }
                        "makeZip" -> {
                            val relDir = call.argument<String>("relativeDir") ?: error("missing relativeDir")
                            val names = call.argument<List<String>>("names")
                            val zipName = call.argument<String>("zipName") ?: "comic.zip"
                            val path = makeZip(relDir, names, zipName)
                            result.success(path)
                        }
                        "shareFiles" -> {
                            val paths = call.argument<List<String>>("paths") ?: error("missing paths")
                            val mime = call.argument<String>("mime") ?: "*/*"
                            val title = call.argument<String>("title") ?: "分享"
                            shareFiles(paths, mime, title)
                            result.success(true)
                        }
                        "setGalleryVisible" -> {
                            val visible = call.argument<Boolean>("visible") ?: false
                            setGalleryVisible(visible)
                            result.success(true)
                        }
                        "setPixivGalleryVisible" -> {
                            val visible = call.argument<Boolean>("visible") ?: false
                            setPixivGalleryVisible(visible)
                            result.success(true)
                        }
                        "convertImage" -> {
                            val bytes = call.argument<ByteArray>("bytes")
                                ?: error("missing bytes")
                            val format = call.argument<String>("format") ?: "jpeg"
                            result.success(convertImage(bytes, format))
                        }
                        "deleteAll" -> {
                            val ok = if (storageRoot().exists()) storageRoot().deleteRecursively() else true
                            result.success(ok)
                        }
                        "rootPath" -> result.success(storageRoot().absolutePath)
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("STORAGE_ERROR", e.message, null)
                }
            }
    }

    /** 真实文件存储目录（应用外部私有目录，免权限，可被 FileProvider 分享）。 */
    private fun storageRoot(): File = File(getExternalFilesDir(null), "JMComic")

    /** 把相对路径安全解析到 storageRoot 内，阻断 ../ 穿越。 */
    private fun safeFile(relative: String): File {
        val clean = relative.replace('\\', '/').trimStart('/')
        val root = storageRoot().canonicalFile
        val f = File(root, clean).canonicalFile
        require(f.path == root.path || f.path.startsWith(root.path + File.separator)) { "invalid path" }
        return f
    }

    /** 追加字节到文件（断点续传的临时分片），自动建父目录。 */
    private fun appendBytes(relative: String, bytes: ByteArray) {
        val f = safeFile(relative)
        f.parentFile?.mkdirs()
        FileOutputStream(f, true).use { it.write(bytes) }
    }

    /** 分享用的缓存目录。 */
    private fun shareDir(): File = File(externalCacheDir, "share").apply { mkdirs() }

    private fun savePage(bytes: ByteArray, relative: String, showInGallery: Boolean): String {
        val clean = relative.replace('\\', '/').trimStart('/')
        val file = File(storageRoot(), clean)
        file.parentFile?.mkdirs()
        FileOutputStream(file).use { it.write(bytes) }
        if (showInGallery) addToGallery(file)
        return file.absolutePath
    }

    private fun listPages(relative: String): List<String> {
        val dir = File(storageRoot(), relative)
        if (!dir.exists()) return emptyList()
        return dir.listFiles()?.filter { it.isFile && !it.name.startsWith(".") }?.map { it.name }?.sorted().orEmpty()
    }

    /** 把指定页（或全部）打成 zip，放到 share 目录，返回绝对路径。 */
    private fun makeZip(relativeDir: String, names: List<String>?, zipName: String): String {
        val dir = File(storageRoot(), relativeDir)
        val files = if (names.isNullOrEmpty()) {
            dir.listFiles()?.filter { it.isFile && !it.name.startsWith(".") }?.sortedBy { it.name }.orEmpty()
        } else {
            names.map { File(dir, it) }.filter { it.exists() }
        }
        val safeZip = zipName.replace(Regex("[\\\\/:*?\"<>|]"), "_").ifEmpty { "comic.zip" }
        val zip = File(shareDir(), safeZip)
        ZipOutputStream(FileOutputStream(zip)).use { zos ->
            for (f in files) {
                zos.putNextEntry(ZipEntry(f.name))
                f.inputStream().use { it.copyTo(zos) }
                zos.closeEntry()
            }
        }
        return zip.absolutePath
    }

    private fun shareFiles(paths: List<String>, mime: String, title: String) {
        val uris = paths.mapNotNull { path ->
            val file = File(path)
            if (!file.exists()) return@mapNotNull null
            try {
                FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            } catch (_: Exception) {
                null
            }
        }
        if (uris.isEmpty()) return
        val intent = if (uris.size == 1) {
            Intent(Intent.ACTION_SEND).apply {
                type = mime
                putExtra(Intent.EXTRA_STREAM, uris.first())
            }
        } else {
            Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                type = if (mime == "*/*") "image/*" else mime
                putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
            }
        }.apply {
            putExtra(Intent.EXTRA_SUBJECT, title)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(intent, title))
    }

    private fun setGalleryVisible(visible: Boolean) {
        if (visible) {
            storageRoot().walkTopDown().filter { it.isFile && !it.name.startsWith(".") }.forEach { addToGallery(it) }
        }
        // 隐藏：MediaStore 里删除对应条目
        if (!visible) removeFromGallery()
    }

    private fun addToGallery(file: File) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val rel = file.absolutePath.substring(storageRoot().absolutePath.length).trimStart('/')
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "JM_${file.name}")
                put(MediaStore.Images.Media.MIME_TYPE, mimeOf(file.name))
                put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/JMComic")
                put(MediaStore.Images.Media.IS_PENDING, 0)
            }
            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            if (uri != null) {
                contentResolver.openOutputStream(uri)?.use { src -> file.inputStream().use { it.copyTo(src) } }
            }
        } else {
            MediaScannerConnection.scanFile(this, arrayOf(file.absolutePath), arrayOf(mimeOf(file.name)), null)
        }
    }

    private fun removeFromGallery() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            contentResolver.delete(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                "${MediaStore.Images.Media.RELATIVE_PATH} LIKE ?",
                arrayOf("%${Environment.DIRECTORY_PICTURES}/JMComic%"),
            )
        }
    }

    /** Pixiv 下载目录的相册可见性：隐藏时把整个目录从媒体扫描里排除。 */
    private fun setPixivGalleryVisible(visible: Boolean) {
        val dir = File(getExternalFilesDir(null), "pixiv_downloads")
        if (!dir.exists()) return
        if (visible) {
            dir.walkTopDown().filter { it.isFile && !it.name.startsWith(".") }.forEach { addPixivToGallery(it) }
        } else {
            // .nomedia 阻止系统相册扫描该目录（对 File 直接扫描的应用也生效）。
            val nomedia = File(dir, ".nomedia")
            if (!nomedia.exists()) nomedia.createNewFile()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                contentResolver.delete(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    "${MediaStore.Images.Media.RELATIVE_PATH} LIKE ?",
                    arrayOf("%pixiv_downloads%"),
                )
            }
        }
    }

    private fun addPixivToGallery(file: File) {
        val nomedia = File(file.parentFile, ".nomedia")
        if (nomedia.exists()) nomedia.delete()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "PX_${file.name}")
                put(MediaStore.Images.Media.MIME_TYPE, mimeOf(file.name))
                put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/PixivDownloads")
                put(MediaStore.Images.Media.IS_PENDING, 0)
            }
            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            if (uri != null) {
                contentResolver.openOutputStream(uri)?.use { src -> file.inputStream().use { it.copyTo(src) } }
            }
        } else {
            MediaScannerConnection.scanFile(this, arrayOf(file.absolutePath), arrayOf(mimeOf(file.name)), null)
        }
    }

    /**
     * 用 Android Bitmap.compress 把图片字节重编码为目标格式。
     * 支持 jpeg / png / webp（API 30+ 支持无损 webp，以下用有损）。
     * ico 由 Dart 侧封装，不在这里处理。
     */
    private fun convertImage(bytes: ByteArray, format: String): ByteArray? {
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
        val compressFormat: Bitmap.CompressFormat
        val quality: Int
        when (format.lowercase()) {
            "jpeg", "jpg" -> {
                compressFormat = Bitmap.CompressFormat.JPEG
                quality = 92
            }
            "png" -> {
                compressFormat = Bitmap.CompressFormat.PNG
                quality = 100
            }
            "webp" -> {
                compressFormat = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    Bitmap.CompressFormat.WEBP_LOSSLESS
                } else {
                    @Suppress("DEPRECATION")
                    Bitmap.CompressFormat.WEBP
                }
                quality = 92
            }
            else -> return null
        }
        val out = ByteArrayOutputStream()
        val ok = bitmap.compress(compressFormat, quality, out)
        bitmap.recycle()
        return if (ok) out.toByteArray() else null
    }

    private fun mimeOf(name: String): String = when {
        name.endsWith(".png", true) -> "image/png"
        name.endsWith(".webp", true) -> "image/webp"
        name.endsWith(".ico", true) -> "image/x-icon"
        name.endsWith(".gif", true) -> "image/gif"
        name.endsWith(".jpg", true) || name.endsWith(".jpeg", true) -> "image/jpeg"
        name.endsWith(".zip", true) -> "application/zip"
        else -> "image/*"
    }
}
