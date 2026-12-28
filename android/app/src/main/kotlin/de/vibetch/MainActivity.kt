package de.vibetch

import android.content.ContentValues
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vibetch/gallery")
            .setMethodCallHandler { call, result ->
                if (call.method != "save") return@setMethodCallHandler result.notImplemented()
                val name = call.argument<String>("name")!!
                val mimeType = call.argument<String>("mimeType")!!
                val bytes = call.argument<ByteArray>("bytes")!!
                thread {
                    val saved = runCatching { saveToGallery(name, mimeType, bytes) }
                    runOnUiThread {
                        saved.fold(
                            { result.success(it) },
                            { result.error("save", it.message, null) },
                        )
                    }
                }
            }
    }

    /**
     * Legt das Bild im Album „Vibetch“ ab, dafür ist keine Berechtigung nötig. Liefert den Namen;
     * gibt es ihn schon, hängt Android eine Nummer an.
     */
    private fun saveToGallery(name: String, mimeType: String, bytes: ByteArray): String {
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, mimeType)
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Vibetch")
            // Bis alles geschrieben ist, sehen andere Apps das Bild nicht.
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val images = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = contentResolver.insert(images, values) ?: throw IOException("Kein Eintrag angelegt")
        try {
            (contentResolver.openOutputStream(uri) ?: throw IOException("Kein Zugriff")).use { it.write(bytes) }
            contentResolver.update(
                uri,
                ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) },
                null,
                null,
            )
        } catch (e: Exception) {
            contentResolver.delete(uri, null, null)
            throw e
        }
        return contentResolver.query(uri, arrayOf(MediaStore.Images.Media.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: name
    }
}
