package com.amerikano.kut.together

import android.content.ContentProvider
import android.content.ContentValues
import android.net.Uri
import android.provider.Settings
import android.util.Log
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.GoogleAuthProvider
import com.google.firebase.firestore.FirebaseFirestore
import org.json.JSONObject

/**
 * Two phones at one online table without any real account (Tools/android_together.py): instead of Google's servers the app talks to
 * their local emulator on the computer, and signs in there by itself as the person after whom this phone is named. Everything
 * else is the app as it is. Only in a build made with -Ptogether; Tools/preflight_android.py refuses to let such a file out.
 */
class Together : ContentProvider() {
    override fun onCreate(): Boolean {
        val phone = context ?: return false
        FirebaseApp.initializeApp(phone, FirebaseOptions.Builder().setProjectId("demo-amerikano").setApplicationId("1:1:android:1").setApiKey("none").build())
        val accounts = FirebaseAuth.getInstance().apply { useEmulator(COMPUTER, 9099) }
        FirebaseFirestore.getInstance().useEmulator(COMPUTER, 8080)
        if (accounts.currentUser == null) {
            val name = Settings.Global.getString(phone.contentResolver, Settings.Global.DEVICE_NAME)
            // The emulator takes the contents of a Google sign-in as they are.
            val google = JSONObject(mapOf("sub" to name, "email" to "$name@example.com", "email_verified" to true, "name" to "$name Familyname"))
            accounts.signInWithCredential(GoogleAuthProvider.getCredential(google.toString(), null)).addOnFailureListener { Log.e("Together", "not signed in", it) }
        }
        return true
    }

    override fun query(uri: Uri, projection: Array<String>?, selection: String?, selectionArgs: Array<String>?, sortOrder: String?) = null
    override fun getType(uri: Uri) = null
    override fun insert(uri: Uri, values: ContentValues?) = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<String>?) = 0

    private companion object {
        /** The computer, as an Android emulator sees it. */
        const val COMPUTER = "10.0.2.2"
    }
}
