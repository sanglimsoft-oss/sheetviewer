package app.sheetviewer

import android.app.Activity
import android.content.Intent
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.text.TextPaint
import android.text.TextUtils
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.Charset
import java.util.concurrent.Executors

private const val MAX_BYTES = 64 * 1024 * 1024
private const val PICK = 4101
private const val SAVE = 4102

class TooLarge : Exception()

/** File access through the Storage Access Framework. No permissions needed. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var incoming: Uri? = null
    private var pending: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null
    private val worker = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A recreated activity keeps its old intent; do not open it twice.
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) incoming = uriOf(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val uri = uriOf(intent) ?: return
        incoming = uri
        channel?.invokeMethod("incoming", null)
    }

    @Suppress("DEPRECATION")
    private fun uriOf(intent: Intent): Uri? {
        val uri = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND ->
                if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                }
            else -> null
        }
        // Only content URIs, so another app cannot point us at private files.
        return uri?.takeIf { it.scheme == "content" }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.sheetviewer/files")
            .apply { setMethodCallHandler(::handle) }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> start(result, PICK, Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                // Providers label CSV files inconsistently, so allow any type.
                type = "*/*"
            })
            "takeIncoming" -> {
                val uri = incoming
                incoming = null
                result.success(uri?.let(::describe))
            }
            "read" -> background(result) { read(Uri.parse(call.argument<String>("token"))) }
            "release" -> {
                try {
                    contentResolver.releasePersistableUriPermission(
                        Uri.parse(call.argument<String>("token")),
                        Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    )
                } catch (_: SecurityException) {
                    // It was never persisted.
                }
                result.success(null)
            }
            "save" -> {
                pendingBytes = call.argument<ByteArray>("bytes")
                start(result, SAVE, Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = call.argument<String>("mimeType")
                    putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                })
            }
            "decodeCp949" -> background(result) { decodeCp949(call.argument<ByteArray>("bytes")!!) }
            "renderPdf" -> background(result) { renderPdf(call) }
            "storageDir" -> result.success(filesDir.absolutePath)
            else -> result.notImplemented()
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: TooLarge) {
                runOnUiThread { result.error("tooLarge", null, null) }
            } catch (e: OutOfMemoryError) {
                runOnUiThread { result.error("tooLarge", null, null) }
            } catch (e: Exception) {
                runOnUiThread { result.error("gone", e.message, null) }
            }
        }
    }

    private fun start(result: MethodChannel.Result, code: Int, intent: Intent) {
        if (pending != null) {
            result.error("busy", null, null)
            return
        }
        pending = result
        try {
            startActivityForResult(intent, code)
        } catch (e: Exception) {
            pending = null
            result.error("unavailable", e.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK && requestCode != SAVE) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pending ?: return
        pending = null
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (requestCode == PICK) {
            result.success(uri?.let(::describe))
            return
        }
        val bytes = pendingBytes
        pendingBytes = null
        if (uri == null || bytes == null) {
            result.success(false)
            return
        }
        background(result) {
            contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
            true
        }
    }

    private fun describe(uri: Uri): Map<String, Any> {
        val persistent = try {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            true
        } catch (_: SecurityException) {
            false
        }
        var name: String? = null
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) name = it.getString(0) }
        } catch (_: Exception) {
            // Fall back to the last path segment.
        }
        return mapOf(
            "token" to uri.toString(),
            "name" to (name ?: uri.lastPathSegment ?: "file"),
            "persistent" to persistent,
        )
    }

    private fun read(uri: Uri): ByteArray {
        val out = ByteArrayOutputStream()
        contentResolver.openInputStream(uri)!!.use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                if (out.size() + count > MAX_BYTES) throw TooLarge()
                out.write(buffer, 0, count)
            }
        }
        return out.toByteArray()
    }

    private fun decodeCp949(bytes: ByteArray): String? {
        val name = listOf("x-windows-949", "MS949", "EUC-KR").firstOrNull(Charset::isSupported)
            ?: return null
        return try {
            Charset.forName(name).newDecoder().decode(ByteBuffer.wrap(bytes)).toString()
        } catch (_: CharacterCodingException) {
            null
        }
    }

    private fun renderPdf(call: MethodCall): ByteArray {
        val width = call.argument<Number>("width")!!.toInt()
        val height = call.argument<Number>("height")!!.toInt()
        val size = call.argument<Number>("fontSize")!!.toFloat()
        val pages = call.argument<List<List<Map<String, Any?>>>>("pages")!!
        val line = Paint().apply {
            style = Paint.Style.STROKE
            strokeWidth = 0.4f
            color = 0xFFBBBBBB.toInt()
        }
        val fill = Paint()
        val text = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textSize = size }
        val document = PdfDocument()
        try {
            pages.forEachIndexed { index, cells ->
                val page = document.startPage(
                    PdfDocument.PageInfo.Builder(width, height, index + 1).create(),
                )
                val canvas = page.canvas
                for (cell in cells) {
                    fun number(key: String) = (cell[key] as Number).toFloat()
                    val x = number("x")
                    val y = number("y")
                    val w = number("w")
                    val h = number("h")
                    (cell["fill"] as Number?)?.let {
                        fill.color = it.toLong().toInt()
                        canvas.drawRect(x, y, x + w, y + h, fill)
                    }
                    canvas.drawRect(x, y, x + w, y + h, line)
                    val value = (cell["text"] as String).replace('\n', ' ')
                    if (value.isEmpty() || w <= 4f) continue
                    text.color = (cell["color"] as Number?)?.toLong()?.toInt() ?: 0xFF000000.toInt()
                    text.typeface = if (cell["bold"] == true) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
                    val shown = TextUtils.ellipsize(value, text, w - 4f, TextUtils.TruncateAt.END).toString()
                    val spare = w - 4f - text.measureText(shown)
                    val shift = when ((cell["align"] as Number).toInt()) {
                        1 -> spare / 2
                        2 -> spare
                        else -> 0f
                    }
                    canvas.drawText(shown, x + 2f + shift, y + h - text.descent() - 1f, text)
                }
                document.finishPage(page)
            }
            val out = ByteArrayOutputStream()
            document.writeTo(out)
            return out.toByteArray()
        } finally {
            document.close()
        }
    }
}
