package com.clinic.dental_clinic

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.print.PrintAttributes
import android.print.PrintManager
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val channelName = "com.clinic.dental_clinic/clinic"
    private val pickImageRequest = 7101
    private val exportBackupRequest = 7102
    private val pickDicomTreeRequest = 7103
    private val pickDicomFilesRequest = 7104
    private val importBackupRequest = 7105
    private var pendingImageResult: MethodChannel.Result? = null
    private var pendingBackupResult: MethodChannel.Result? = null
    private var pendingBackupPath: String? = null
    private var pendingDicomResult: MethodChannel.Result? = null
    private var pendingImportResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickClinicalImage" -> pickClinicalImage(result)
                    "pickCbctSeries" -> pickCbctSeries(result)
                    "pickDicomFiles" -> pickDicomFiles(result)
                    "printPrescription" -> printPrescription(call.arguments as? Map<*, *>, result)
                    "openWhatsAppMessage" -> openWhatsAppMessage(call.arguments as? Map<*, *>, result)
                    "exportEncryptedBackup" -> exportEncryptedBackup(call.arguments as? Map<*, *>, result)
                    "pickBackupForRestore" -> pickBackupForRestore(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun pickBackupForRestore(result: MethodChannel.Result) {
        if (pendingImportResult != null) {
            result.error("picker_busy", "هناك عملية استرجاع قيد التنفيذ", null)
            return
        }
        pendingImportResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        startActivityForResult(intent, importBackupRequest)
    }

    private fun exportEncryptedBackup(args: Map<*, *>?, result: MethodChannel.Result) {
        val path = args?.get("path")?.toString().orEmpty()
        if (path.isBlank() || !File(path).isFile) {
            result.error("backup_missing", "ملف النسخة الاحتياطية غير موجود", null)
            return
        }
        if (pendingBackupResult != null) {
            result.error("backup_busy", "هناك عملية تصدير أخرى قيد التنفيذ", null)
            return
        }
        pendingBackupPath = path
        pendingBackupResult = result
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, File(path).name)
        }
        startActivityForResult(intent, exportBackupRequest)
    }

    private fun pickClinicalImage(result: MethodChannel.Result) {
        if (pendingImageResult != null) {
            result.error("picker_busy", "An image picker is already open", null)
            return
        }
        pendingImageResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
        }
        startActivityForResult(intent, pickImageRequest)
    }

    private fun pickCbctSeries(result: MethodChannel.Result) {
        if (pendingDicomResult != null) {
            result.error("picker_busy", "هناك عملية استيراد أخرى قيد التنفيذ", null)
            return
        }
        pendingDicomResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        startActivityForResult(intent, pickDicomTreeRequest)
    }

    private fun pickDicomFiles(result: MethodChannel.Result) {
        if (pendingDicomResult != null) {
            result.error("picker_busy", "هناك عملية استيراد أخرى قيد التنفيذ", null)
            return
        }
        pendingDicomResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        startActivityForResult(intent, pickDicomFilesRequest)
    }

    @Deprecated("Deprecated in Android, retained for compatibility with FlutterActivity result handling")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == importBackupRequest) {
            val callback = pendingImportResult ?: return
            pendingImportResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                callback.success(null)
                return
            }
            Thread {
                val folder = File(cacheDir, "clinic_restore").apply { mkdirs() }
                val target = File(folder, "${UUID.randomUUID()}.db")
                try {
                    val input = contentResolver.openInputStream(uri)
                        ?: throw IllegalStateException("تعذر قراءة الملف")
                    input.use { source -> target.outputStream().use { source.copyTo(it) } }
                    runOnUiThread { callback.success(target.absolutePath) }
                } catch (error: Exception) {
                    target.delete()
                    runOnUiThread { callback.error("backup_import_failed", error.message, null) }
                }
            }.start()
            return
        }
        if (requestCode == exportBackupRequest) {
            val callback = pendingBackupResult ?: return
            val sourcePath = pendingBackupPath
            pendingBackupResult = null
            pendingBackupPath = null
            if (resultCode != Activity.RESULT_OK || data?.data == null || sourcePath == null) {
                callback.success(false)
                return
            }
            try {
                contentResolver.openOutputStream(data.data!!, "w").use { output ->
                    requireNotNull(output) { "تعذر فتح وجهة الحفظ" }
                    File(sourcePath).inputStream().use { input -> input.copyTo(output) }
                }
                callback.success(true)
            } catch (error: Exception) {
                callback.error("backup_export_failed", error.message, null)
            }
            return
        }
        if (requestCode == pickDicomFilesRequest) {
            val callback = pendingDicomResult ?: return
            val uris = mutableListOf<Uri>()
            data?.clipData?.let { clip -> for (i in 0 until clip.itemCount) uris.add(clip.getItemAt(i).uri) }
            if (uris.isEmpty()) data?.data?.let { uris.add(it) }
            if (resultCode != Activity.RESULT_OK || uris.isEmpty()) {
                pendingDicomResult = null
                callback.success(null)
                return
            }
            val seriesId = UUID.randomUUID().toString()
            Thread {
                try {
                    val folder = File(File(filesDir, "clinic_cbct"), seriesId).apply { mkdirs() }
                    val copied = uris.mapIndexed { index, uri ->
                        val name = contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                            val column = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                            if (column >= 0 && cursor.moveToFirst()) cursor.getString(column) else null
                        } ?: "DICOM ${index + 1}"
                        val target = File(folder, "slice-${index.toString().padStart(5, '0')}.dcm")
                        contentResolver.openInputStream(uri).use { input ->
                            requireNotNull(input) { "تعذر قراءة الملف" }
                            target.outputStream().use { output -> input.copyTo(output) }
                        }
                        mapOf("path" to target.absolutePath, "name" to name)
                    }
                    runOnUiThread { pendingDicomResult = null; callback.success(mapOf("seriesId" to seriesId, "files" to copied)) }
                } catch (error: Exception) {
                    runOnUiThread { pendingDicomResult = null; callback.error("dicom_import_failed", error.message, null) }
                }
            }.start()
            return
        }
        if (requestCode == pickDicomTreeRequest) {
            val callback = pendingDicomResult ?: return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                pendingDicomResult = null
                callback.success(null)
                return
            }
            val treeUri = data.data!!
            val seriesId = UUID.randomUUID().toString()
            Thread {
                try {
                    val folder = File(File(filesDir, "clinic_cbct"), seriesId).apply { mkdirs() }
                    val copied = mutableListOf<Map<String, String>>()
                    copyDicomTree(treeUri, folder, copied)
                    copied.sortBy { it["name"]?.lowercase() }
                    runOnUiThread {
                        pendingDicomResult = null
                        if (copied.isEmpty()) {
                            folder.deleteRecursively()
                            callback.error("dicom_empty", "لم نعثر على ملفات DICOM داخل المجلد المحدد", null)
                        } else {
                            callback.success(mapOf("seriesId" to seriesId, "files" to copied))
                        }
                    }
                } catch (error: Exception) {
                    runOnUiThread {
                        pendingDicomResult = null
                        callback.error("dicom_import_failed", error.message, null)
                    }
                }
            }.start()
            return
        }
        if (requestCode != pickImageRequest) return
        val callback = pendingImageResult ?: return
        pendingImageResult = null
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null)
            return
        }
        try {
            val uri = data.data!!
            val mimeType = contentResolver.getType(uri) ?: "image/jpeg"
            val extension = when (mimeType.lowercase()) {
                "image/png" -> ".png"
                "image/webp" -> ".webp"
                else -> ".jpg"
            }
            val folder = File(filesDir, "clinic_images").apply { mkdirs() }
            val file = File(folder, "${UUID.randomUUID()}$extension")
            contentResolver.openInputStream(uri).use { input ->
                requireNotNull(input) { "Could not open the selected image" }
                file.outputStream().use { output -> input.copyTo(output) }
            }
            val displayName = contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val index = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                if (index >= 0 && cursor.moveToFirst()) cursor.getString(index) else null
            } ?: file.name
            callback.success(mapOf("path" to file.absolutePath, "name" to displayName, "mimeType" to mimeType))
        } catch (error: Exception) {
            callback.error("image_copy_failed", error.message, null)
        }
    }

    private fun copyDicomTree(
        treeUri: Uri,
        destination: File,
        copied: MutableList<Map<String, String>>,
    ) {
        val rootId = DocumentsContract.getTreeDocumentId(treeUri)
        val rootDocument = DocumentsContract.buildDocumentUriUsingTree(treeUri, rootId)
        copyDicomDocument(treeUri, rootDocument, destination, copied)
    }

    private fun copyDicomDocument(
        treeUri: Uri,
        documentUri: Uri,
        destination: File,
        copied: MutableList<Map<String, String>>,
    ) {
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        contentResolver.query(documentUri, projection, null, null, null)?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameColumn = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeColumn = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_MIME_TYPE)
            if (!cursor.moveToFirst()) return
            val documentId = cursor.getString(idColumn)
            val name = cursor.getString(nameColumn) ?: ""
            val mime = cursor.getString(mimeColumn)
            if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, documentId)
                contentResolver.query(childrenUri, projection, null, null, null)?.use { children ->
                    while (children.moveToNext()) {
                        val childId = children.getString(children.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DOCUMENT_ID))
                        val childUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, childId)
                        copyDicomDocument(treeUri, childUri, destination, copied)
                    }
                }
            } else if (name.endsWith(".dcm", ignoreCase = true) || mime == "application/dicom" || hasDicomPreamble(documentUri)) {
                val target = File(destination, "slice-${copied.size.toString().padStart(5, '0')}.dcm")
                contentResolver.openInputStream(documentUri).use { input ->
                    requireNotNull(input) { "تعذر قراءة الملف $name" }
                    target.outputStream().use { output -> input.copyTo(output) }
                }
                copied.add(mapOf("path" to target.absolutePath, "name" to name))
            }
        }
    }

    private fun hasDicomPreamble(uri: Uri): Boolean {
        return try {
            contentResolver.openInputStream(uri)?.use { input ->
                val header = ByteArray(132)
                var offset = 0
                while (offset < header.size) {
                    val count = input.read(header, offset, header.size - offset)
                    if (count <= 0) break
                    offset += count
                }
                offset == 132 && header[128] == 68.toByte() && header[129] == 73.toByte() &&
                    header[130] == 67.toByte() && header[131] == 77.toByte()
            } ?: false
        } catch (_: Exception) { false }
    }

    private fun printPrescription(args: Map<*, *>?, result: MethodChannel.Result) {
        try {
            val data = args ?: emptyMap<Any, Any>()
            fun value(key: String) = escapeHtml(data[key]?.toString().orEmpty())
            val items = data["items"]?.toString()?.let {
                try { org.json.JSONArray(it) } catch (_: Exception) { null }
            }
            val medications = if (items != null) {
                (0 until items.length()).joinToString("") { index ->
                    val item = items.getJSONObject(index)
                    fun field(key: String) = escapeHtml(item.optString(key, ""))
                    """<div class="rx">${field("medication")} ${field("strength")}</div>
                    <p>الجرعة: ${field("dose")}<br>التكرار: ${field("frequency")}<br>المدة: ${field("duration")}<br>الكمية: ${field("quantity")}</p>
                    <p>تعليمات: ${field("instructions")}</p>"""
                }
            } else {
                """<div class="rx">${value("medication")} ${value("strength")}</div>
                <p>الجرعة: ${value("dose")}<br>التكرار: ${value("frequency")}<br>المدة: ${value("duration")}<br>الكمية: ${value("quantity")}</p>
                <p>تعليمات: ${value("instructions")}</p>"""
            }
            val html = """
                <html dir="rtl"><meta charset="utf-8"><style>
                body{font-family:sans-serif;padding:34px;color:#173b39}h1{font-size:24px;border-bottom:2px solid #247b73;padding-bottom:12px}
                .meta{margin:18px 0;padding:12px;background:#eef6f2;border-radius:8px}.rx{font-size:22px;font-weight:bold;margin-top:26px}
                p{font-size:16px;line-height:1.8}.line{border-bottom:1px solid #bbb;margin-top:35px;width:45%}
                </style><body><h1>وصفة طبية · ${value("clinic")}</h1>
                <div class="meta">المريض: ${value("patient")}<br>الطبيب: ${value("clinician")}<br>التاريخ: ${value("date")}</div>
                $medications<div class="line">توقيع الطبيب</div></body></html>
            """.trimIndent()
            val printManager = getSystemService(PRINT_SERVICE) as PrintManager
            val webView = WebView(this)
            webView.settings.defaultTextEncodingName = "UTF-8"
            webView.webViewClient = object : WebViewClient() {
                override fun onPageFinished(view: WebView, url: String?) {
                    val adapter = view.createPrintDocumentAdapter("وصفة طبية")
                    printManager.print("وصفة طبية", adapter, PrintAttributes.Builder().build())
                    result.success(null)
                    view.postDelayed({ view.destroy() }, 1000)
                }
            }
            webView.loadDataWithBaseURL(null, html, "text/HTML", "UTF-8", null)
        } catch (error: Exception) {
            result.error("print_failed", error.message, null)
        }
    }

    private fun openWhatsAppMessage(args: Map<*, *>?, result: MethodChannel.Result) {
        val values = args ?: emptyMap<Any, Any>()
        val phone = values["phone"]?.toString().orEmpty().filter { it.isDigit() }
        val message = values["message"]?.toString().orEmpty()
        if (phone.length < 8 || message.isBlank()) {
            result.error("invalid_whatsapp_data", "Enter a valid international phone number and message", null)
            return
        }
        try {
            val uri = Uri.parse("https://wa.me/$phone?text=${Uri.encode(message)}")
            startActivity(Intent(Intent.ACTION_VIEW, uri))
            result.success(null)
        } catch (error: Exception) {
            result.error("whatsapp_open_failed", error.message, null)
        }
    }

    private fun escapeHtml(text: String): String = text
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace("\"", "&quot;")
        .replace("'", "&#39;")
}
