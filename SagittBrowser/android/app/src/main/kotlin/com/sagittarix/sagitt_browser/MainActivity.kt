package com.sagittarix.sagitt_browser

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** Saves posts into a folder the user picks in the system file picker. */
class MainActivity : FlutterActivity() {
    private val exportIo = Executors.newSingleThreadExecutor()
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, EXPORT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickFolder" -> pickFolder(result)
                    "listFiles" -> inBackground(result) { listFiles(tree(call)) }
                    "saveFile" -> inBackground(result) {
                        saveFile(
                            tree(call),
                            call.argument<String>("name")!!,
                            File(call.argument<String>("path")!!),
                        )
                        null
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        exportIo.shutdown()
        super.onDestroy()
    }

    private fun tree(call: MethodCall) = Uri.parse(call.argument<String>("tree")!!)

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        exportIo.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("export_failed", e.message, null) }
            }
        }
    }

    private fun pickFolder(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "The folder picker is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
        )
        try {
            pendingPick = result
            startActivityForResult(intent, PICK_FOLDER_REQUEST)
        } catch (e: ActivityNotFoundException) {
            pendingPick = null
            result.error("no_picker", "This device has no folder picker", null)
        }
    }

    @Deprecated("Required by FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_FOLDER_REQUEST) return
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        pendingPick?.success(uri?.toString())
        pendingPick = null
    }

    /** Names of the files with content; providers may not report a size. */
    private fun listFiles(tree: Uri): List<String> {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val columns = arrayOf(
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
            Document.COLUMN_SIZE,
        )
        val names = mutableListOf<String>()
        contentResolver.query(children, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                if (c.getString(1) == Document.MIME_TYPE_DIR) continue
                if (c.isNull(2) || c.getLong(2) > 0) names.add(c.getString(0))
            }
        } ?: error("Could not read the folder")
        return names
    }

    private fun saveFile(tree: Uri, name: String, source: File) {
        val folder = DocumentsContract.buildDocumentUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val mime = MimeTypeMap.getSingleton()
            .getMimeTypeFromExtension(name.substringAfterLast('.', ""))
            ?: "application/octet-stream"
        val target = DocumentsContract.createDocument(contentResolver, folder, mime, name)
            ?: error("Could not create $name")
        try {
            val output = contentResolver.openOutputStream(target, "w")
                ?: error("Could not write $name")
            output.use { out -> source.inputStream().use { it.copyTo(out) } }
        } catch (e: Exception) {
            // Never leave half a file: it would count as saved next time.
            runCatching { DocumentsContract.deleteDocument(contentResolver, target) }
            throw e
        }
    }

    private companion object {
        const val EXPORT_CHANNEL = "sagitt_browser/export"
        const val PICK_FOLDER_REQUEST = 7301
    }
}
