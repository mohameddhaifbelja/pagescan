package com.pagescan.pagescan

import android.content.ContentValues
import android.os.Build
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pagescan/downloads")
            .setMethodCallHandler { call, result ->
                if (call.method != "save") return@setMethodCallHandler result.notImplemented()
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    return@setMethodCallHandler result.error("unsupported", "Needs Android 10", null)
                }
                val path = call.argument<String>("path")!!
                val name = call.argument<String>("name")!!
                val mimeType = call.argument<String>("mimeType")!!
                Thread {
                    val error = try {
                        saveToDownloads(File(path), name, mimeType)
                        null
                    } catch (e: IOException) {
                        e.message ?: "write failed"
                    } catch (e: RuntimeException) {
                        // Covers SecurityException and MediaStore failures such as SQLiteFullException.
                        e.message ?: e.javaClass.simpleName
                    }
                    runOnUiThread {
                        if (error == null) result.success(null) else result.error("io", error, null)
                    }
                }.start()
            }
    }

    // MediaStore.Downloads needs no storage permission on Android 10+; IS_PENDING hides the file until it is complete.
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun saveToDownloads(source: File, name: String, mimeType: String) {
        val resolver = contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, mimeType)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("MediaStore refused the file")
        try {
            resolver.openOutputStream(uri)?.use { out -> source.inputStream().use { it.copyTo(out) } }
                ?: throw IOException("Could not open the new file")
            resolver.update(uri, ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }, null, null)
        } catch (e: IOException) {
            resolver.delete(uri, null, null)
            throw e
        } catch (e: RuntimeException) {
            resolver.delete(uri, null, null)
            throw e
        }
    }
}
