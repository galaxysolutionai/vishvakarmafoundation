package com.luhar.vishvakrmafoundation

import android.app.Application
import android.content.Context
import android.util.Log
import java.io.File
import java.security.KeyStore

/**
 * Repairs the saved Firebase login before Firebase starts.
 *
 * firebase-auth 23.2.1 encrypts the login with a key held in this phone's Android Keystore.
 * If an Android backup restored the encrypted files without that key, the SDK can neither
 * read nor save a login, so every start shows the login screen (firebase-android-sdk #7111).
 */
class VishvakarmaApp : Application() {

    // FirebaseInitProvider runs before onCreate(), so the repair has to happen here.
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        try {
            removeUnreadableLogin()
        } catch (e: Exception) {
            Log.w(TAG, "saved login check failed", e)
        }
    }

    private fun removeUnreadableLogin() {
        val files = File(applicationInfo.dataDir, "shared_prefs").list() ?: return
        val ids = files
            .filter { it.startsWith(CRYPTO_PREFS) && it.endsWith(".xml") }
            .map { it.removePrefix(CRYPTO_PREFS).removeSuffix(".xml") }
        if (ids.isEmpty()) return

        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        for (id in ids) {
            val crypto = getSharedPreferences(CRYPTO_PREFS + id, MODE_PRIVATE)
            // A healthy login always has its key; only orphaned data is removed.
            if (!crypto.contains(KEYSET) || keyStore.containsAlias(KEY_ALIAS + id)) continue
            getSharedPreferences(STORE_PREFS + id, MODE_PRIVATE).edit().clear().commit()
            crypto.edit().remove(KEYSET).commit()
            Log.i(TAG, "removed unreadable saved login")
        }
    }

    private companion object {
        const val TAG = "VishvakarmaApp"
        const val CRYPTO_PREFS = "com.google.firebase.auth.api.crypto."
        const val STORE_PREFS = "com.google.firebase.auth.api.Store."
        const val KEYSET = "StorageCryptoKeyset"
        const val KEY_ALIAS = "firebear_main_key_id_for_storage_crypto."
    }
}
