package si.studyflow.studyflow

import android.app.Activity
import android.content.Intent
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val requestDocument = 1106
    private var pending: MethodChannel.Result? = null
    private val extensions = listOf(
        "pdf", "doc", "docx", "ppt", "pptx", "xls", "xlsx", "odt", "odp",
        "txt", "rtf", "jpg", "jpeg", "png", "webp", "heic"
    )
    private val directory get() = File(filesDir, "materials")
    private fun mime(ext: String) = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "studyflow/materials")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "pick" -> {
                            if (pending != null) {
                                result.error("busy", null, null)
                                return@setMethodCallHandler
                            }
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(Intent.EXTRA_MIME_TYPES, extensions.mapNotNull { mime(it) }.distinct().toTypedArray())
                            }
                            startActivityForResult(intent, requestDocument)
                            pending = result
                        }
                        "open", "remove" -> {
                            val key = call.arguments as String
                            require(Regex("[a-f0-9-]{36}[.][a-z0-9]+").matches(key))
                            val file = File(directory, key)
                            if (call.method == "remove") {
                                check(!file.exists() || file.delete())
                            } else {
                                check(file.isFile)
                                val uri = FileProvider.getUriForFile(this, "$packageName.materials", file)
                                startActivity(Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(uri, mime(file.extension))
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                })
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("unavailable", null, null)
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != requestDocument) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        Thread {
            var partial: File? = null
            try {
                val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: error("name")
                val ext = name.substringAfterLast('.', "").lowercase()
                if (ext !in extensions || mime(ext) == null) {
                    runOnUiThread { result.error("format", null, null) }
                    return@Thread
                }
                directory.mkdirs()
                val target = File(directory, "${UUID.randomUUID()}.$ext")
                partial = target
                val limit = 50L * 1024 * 1024
                var size = 0L
                contentResolver.openInputStream(uri)!!.use { input ->
                    target.outputStream().use { output ->
                        val buffer = ByteArray(65536)
                        while (true) {
                            val n = input.read(buffer)
                            if (n < 0) break
                            size += n
                            if (size > limit) break
                            output.write(buffer, 0, n)
                        }
                    }
                }
                if (size == 0L || size > limit) {
                    target.delete()
                    runOnUiThread { result.error("size", null, null) }
                } else {
                    runOnUiThread { result.success(mapOf("key" to target.name, "name" to name, "size" to size)) }
                }
            } catch (e: Exception) {
                partial?.delete()
                runOnUiThread { result.error("copy", null, null) }
            }
        }.start()
    }
}
