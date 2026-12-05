package com.Steve1623.FlutterJM3

import android.app.DownloadManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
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
import java.io.File
import java.io.FileOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class MainActivity : FlutterActivity() {
    private val channel = "flutterjm/storage"
    private val updateChannel = "flutterjm/update"

    companion object {
        private const val PENDING_PREFS = "flutterjm_update"
        private const val PENDING_KEY = "pending_delete_ids"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 上次拉起安装时记下的 APK：此刻安装器早已读完，可安全清理。
        cleanupPendingDownloads()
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

        // ---- 应用更新：打开链接 / 系统下载器下载 APK / 安装 ----
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannel)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "openUrl" -> {
                            val url = call.argument<String>("url") ?: error("missing url")
                            startActivity(
                                Intent(Intent.ACTION_VIEW, Uri.parse(url))
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(true)
                        }
                        "download" -> {
                            val url = call.argument<String>("url") ?: error("missing url")
                            val fileName = call.argument<String>("fileName") ?: "update.apk"
                            result.success(enqueueDownload(url, fileName))
                        }
                        "downloadStatus" -> {
                            val id = (call.argument<Number>("id") ?: error("missing id")).toLong()
                            result.success(downloadStatus(id))
                        }
                        "install" -> {
                            val id = (call.argument<Number>("id") ?: error("missing id")).toLong()
                            installDownloaded(id)
                            result.success(true)
                        }
                        "deleteDownload" -> {
                            val id = (call.argument<Number>("id") ?: error("missing id")).toLong()
                            deleteDownloaded(id)
                            result.success(true)
                        }
                        "versionInfo" -> {
                            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.getPackageInfo(
                                    packageName,
                                    PackageManager.PackageInfoFlags.of(0)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.getPackageInfo(packageName, 0)
                            }
                            val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                info.longVersionCode.toInt()
                            } else {
                                @Suppress("DEPRECATION")
                                info.versionCode
                            }
                            result.success(
                                mapOf(
                                    "versionName" to (info.versionName ?: ""),
                                    "versionCode" to code,
                                )
                            )
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("UPDATE_ERROR", e.message, null)
                }
            }
    }

    /** 交给系统 DownloadManager：通知栏自带下载进度，无需自己画通知。 */
    private fun enqueueDownload(url: String, fileName: String): Long {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val safeName = fileName.replace(Regex("[\\\\/:*?\"<>|]"), "_").ifEmpty { "update.apk" }
        val request = DownloadManager.Request(Uri.parse(url))
            .setTitle(safeName)
            .setDescription("正在下载更新")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            .setDestinationInExternalFilesDir(this, Environment.DIRECTORY_DOWNLOADS, safeName)
            .setAllowedOverMetered(true)
            .setAllowedOverRoaming(true)
        return manager.enqueue(request)
    }

    /** 查询下载进度：{status, downloaded, total}。 */
    private fun downloadStatus(id: Long): Map<String, Any> {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        manager.query(DownloadManager.Query().setFilterById(id))?.use { cursor ->
            if (cursor.moveToFirst()) {
                val status = cursor.getInt(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS)
                )
                val downloaded = cursor.getLong(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
                )
                val total = cursor.getLong(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
                )
                return mapOf("status" to status, "downloaded" to downloaded, "total" to total)
            }
        }
        return mapOf("status" to 16, "downloaded" to 0L, "total" to 0L)
    }

    /** 调起系统安装器（需要「安装未知应用」权限，由系统弹授权）。 */
    private fun installDownloaded(id: Long) {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        var localPath: String? = null
        manager.query(DownloadManager.Query().setFilterById(id))?.use { cursor ->
            if (cursor.moveToFirst()) {
                val uriString = cursor.getString(
                    cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_LOCAL_URI)
                )
                localPath = Uri.parse(uriString).path
            }
        }
        val path = localPath ?: error("下载文件不存在")
        val file = File(path)
        require(file.exists()) { "下载文件不存在" }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        // 安装器是异步读取这个文件的，不能马上删；记下来次进入 app 时清理。
        markPendingDelete(id)
    }

    /** 记下「安装后待清理」的下载 id（覆盖安装会保留 SharedPreferences）。 */
    private fun markPendingDelete(id: Long) {
        val prefs = getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE)
        val ids = (prefs.getString(PENDING_KEY, "") ?: "")
            .split(',')
            .mapNotNull { it.toLongOrNull() }
            .toMutableSet()
        ids.add(id)
        prefs.edit().putString(PENDING_KEY, ids.joinToString(",")).apply()
    }

    /** 清理上次安装留下的 APK；只在 app 启动时调用，此时安装器已读完文件。 */
    private fun cleanupPendingDownloads() {
        val prefs = getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE)
        val ids = (prefs.getString(PENDING_KEY, "") ?: "")
            .split(',')
            .mapNotNull { it.toLongOrNull() }
        if (ids.isEmpty()) return
        ids.forEach { deleteDownloaded(it) }
        prefs.edit().remove(PENDING_KEY).apply()
    }

    /** 删除一次下载：既删 DownloadManager 记录，也删落盘的 APK 文件。 */
    private fun deleteDownloaded(id: Long) {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        var localPath: String? = null
        manager.query(DownloadManager.Query().setFilterById(id))?.use { cursor ->
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(DownloadManager.COLUMN_LOCAL_URI)
                if (idx >= 0) {
                    val uriString = cursor.getString(idx)
                    if (!uriString.isNullOrEmpty()) {
                        localPath = Uri.parse(uriString).path
                    }
                }
            }
        }
        try {
            manager.remove(id)
        } catch (_: Exception) {
        }
        localPath?.let { path ->
            try {
                val file = File(path)
                if (file.exists()) file.delete()
            } catch (_: Exception) {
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

    private fun mimeOf(name: String): String = when {
        name.endsWith(".png", true) -> "image/png"
        name.endsWith(".webp", true) -> "image/webp"
        name.endsWith(".gif", true) -> "image/gif"
        name.endsWith(".jpg", true) || name.endsWith(".jpeg", true) -> "image/jpeg"
        name.endsWith(".zip", true) -> "application/zip"
        else -> "image/*"
    }
}
