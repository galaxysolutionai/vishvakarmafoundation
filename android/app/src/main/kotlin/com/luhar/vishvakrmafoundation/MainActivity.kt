package com.luhar.vishvakrmafoundation

import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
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
                val phone = normalizeWhatsappPhone(call.argument<String>("phone").orEmpty())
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
        val whatsapp = resolveWhatsappPackage()
            ?: throw IllegalStateException("WhatsApp is not installed.")
        val source = File(path)
        require(source.exists() && source.length() > 100L) {
            "Receipt image is not ready yet. Try again."
        }
        val uri = stageReceiptImage(path)
        grantUriPermission(whatsapp, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)

        // One WhatsApp launch only, after the receipt file is fully staged.
        val share = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            setPackage(whatsapp)
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_TEXT, text)
            putExtra("jid", "$phone@s.whatsapp.net")
            clipData = ClipData.newRawUri(null, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(share)
    }

    private fun stageReceiptImage(path: String): Uri {
        val source = File(path)
        val root = File(cacheDir, "whatsapp_share_plus")
        root.listFiles()?.forEach {
            if (it.name.startsWith("receipt_") &&
                System.currentTimeMillis() - it.lastModified() > 60 * 60 * 1000L
            ) {
                it.deleteRecursively()
            }
        }
        val dir = File(root, "receipt_${UUID.randomUUID()}")
        if (!dir.mkdirs()) throw IllegalStateException("Could not prepare receipt image.")
        val destination = File(dir, source.name)
        source.copyTo(destination, overwrite = true)
        require(destination.exists() && destination.length() > 100L) {
            "Could not prepare receipt image."
        }
        return FileProvider.getUriForFile(
            this,
            "$packageName.whatsapp_share_plus.fileprovider",
            destination
        )
    }

    private fun resolveWhatsappPackage(): String? {
        val pm = packageManager
        for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b")) {
            try {
                pm.getPackageInfo(pkg, 0)
                return pkg
            } catch (_: PackageManager.NameNotFoundException) {
            }
        }
        return null
    }

    /** India 10-digit mobiles → prefix 91; keeps digits only. */
    private fun normalizeWhatsappPhone(raw: String): String {
        var digits = raw.filter { it.isDigit() }
        if (digits.startsWith("00") && digits.length > 10) {
            digits = digits.drop(2)
        }
        while (digits.length > 10 && digits.startsWith("0")) {
            digits = digits.drop(1)
        }
        if (digits.length == 10 && digits.first() in '6'..'9') {
            digits = "91$digits"
        }
        return digits
    }
}
