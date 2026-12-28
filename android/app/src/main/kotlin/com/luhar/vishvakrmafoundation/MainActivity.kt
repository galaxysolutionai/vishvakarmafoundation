package com.luhar.vishvakrmafoundation

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "vishvakarma/whatsapp_receipt"
        ).setMethodCallHandler { call, result ->
            if (call.method != "shareReceipt") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val phone = call.argument<String>("phone").orEmpty()
                val path = call.argument<String>("path").orEmpty()
                val text = call.argument<String>("text").orEmpty()
                require(phone.isNotEmpty() && phone.all { it in '0'..'9' }) {
                    "Enter a valid WhatsApp number."
                }
                shareReceipt(phone, path, text)
                result.success(null)
            } catch (e: Exception) {
                result.error("WHATSAPP_SHARE_ERROR", e.message, null)
            }
        }
    }

    private fun shareReceipt(phone: String, path: String, text: String) {
        val whatsapp = "com.whatsapp"
        val source = File(path)
        // Reuse the existing sharing provider, which only exposes this cache directory.
        val root = File(cacheDir, "whatsapp_share_plus")
        root.listFiles()?.forEach {
            if (it.name.startsWith("receipt_") &&
                System.currentTimeMillis() - it.lastModified() > 60 * 60 * 1000L) {
                it.deleteRecursively()
            }
        }
        val dir = File(root, "receipt_${UUID.randomUUID()}")
        if (!dir.mkdirs()) throw IllegalStateException("Could not prepare receipt image.")
        val destination = File(dir, source.name)
        source.copyTo(destination, overwrite = true)
        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.whatsapp_share_plus.fileprovider",
            destination
        )
        grantUriPermission(whatsapp, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)

        val share = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            setPackage(whatsapp)
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_TEXT, text)
            putExtra("jid", "$phone@s.whatsapp.net")
            clipData = ClipData.newRawUri(null, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }

        // WhatsApp can ignore the recipient of an image share when no chat exists yet.
        // Open that number's conversation first, while this app is still in the foreground.
        try {
            val open = Intent(
                Intent.ACTION_VIEW,
                Uri.parse("whatsapp://send?phone=$phone")
            ).apply {
                setPackage(whatsapp)
            }
            startActivity(open)
        } catch (_: Exception) {
            // Continue with the image share if the chat link cannot be opened.
        }

        startActivity(share)
    }
}
