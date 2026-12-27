package com.amerikano.kut.online

import android.content.Context
import com.amerikano.kut.text.L
import com.google.firebase.FirebaseApp

/**
 * Online play is there when the build contains the owner's google-services.json (docs/RELEASE.md). Without it the app
 * works against the computer only, and nothing about online play is shown.
 */
object Backend {
    var isConfigured = false
        internal set
    /** The id Google sign-in needs. Null: the button is not shown, because it could not work. */
    var googleClientId: String? = null
        internal set

    fun start(context: Context) {
        isConfigured = FirebaseApp.getApps(context).isNotEmpty()
        if (isConfigured) googleClientId = context.resources.getIdentifier("default_web_client_id", "string", context.packageName)
            .takeIf { it != 0 }?.let { context.getString(it) }?.takeIf { it.isNotEmpty() }
        Account.start(context)
    }

    /** What went wrong, in words that help. Technical messages are never shown. */
    fun explain(error: Throwable): String = L((error as? RoomError)?.key ?: "error.network")
}
