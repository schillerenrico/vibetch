package de.vibetch

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** Bild, das eine andere App übergeben hat, bis Dart es abholt. */
    private var handedOver: Uri? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        handedOver = imageOf(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handedOver = imageOf(intent) ?: return
        channel?.invokeMethod("handedOver", null)
    }

    /** Bild aus „Bearbeiten mit“ oder „Öffnen mit“. */
    private fun imageOf(intent: Intent) = when (intent.action) {
        Intent.ACTION_EDIT, Intent.ACTION_VIEW -> intent.data
        else -> null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vibetch/gallery").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "save" -> {
                        val name = call.argument<String>("name")!!
                        val mimeType = call.argument<String>("mimeType")!!
                        val bytes = call.argument<ByteArray>("bytes")!!
                        inBackground(result) { saveToGallery(name, mimeType, bytes) }
                    }
                    "takeHandedOver" -> {
                        val uri = handedOver
                        handedOver = null
                        if (uri == null) result.success(null) else inBackground(result) { read(uri) }
                    }
                    // Außerhalb der Datensicherung, damit geöffnete Bilder das Gerät nicht verlassen.
                    "privateFolder" -> result.success(noBackupFilesDir.path)
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun inBackground(result: MethodChannel.Result, action: () -> Any) {
        thread {
            val outcome = runCatching(action)
            runOnUiThread {
                outcome.fold(
                    { result.success(it) },
                    { result.error("gallery", it.message, null) },
                )
            }
        }
    }

    private fun read(uri: Uri): Map<String, Any> {
        val bytes = (contentResolver.openInputStream(uri) ?: throw IOException("Kein Zugriff")).use { it.readBytes() }
        // Nicht jede App nennt einen Namen, das Bild geht auch ohne auf.
        val name = runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
        }.getOrNull() ?: "Bild"
        // An der Endung hängt, in welchem Format gespeichert wird.
        val isJpeg = contentResolver.getType(uri) == "image/jpeg"
        val hasEnding = name.endsWith(".jpg", true) || name.endsWith(".jpeg", true)
        return mapOf("name" to if (isJpeg && !hasEnding) "$name.jpg" else name, "bytes" to bytes)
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
