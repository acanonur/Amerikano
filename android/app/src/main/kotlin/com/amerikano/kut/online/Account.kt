package com.amerikano.kut.online

import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.edit
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import com.amerikano.core.NameRules
import com.amerikano.core.GameJson
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.text.L
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.firebase.auth.AuthCredential
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser
import com.google.firebase.auth.GoogleAuthProvider
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.Serializable
import java.util.UUID

/** The person who plays: a name on this phone (guest), or a Google account for online tables. */
@Serializable
data class AppUser(val uid: String, val name: String, val isGuest: Boolean)

object Account {
    var user by mutableStateOf<AppUser?>(null)
        internal set
    /** Something could not be done; the text says what in plain words. */
    var error by mutableStateOf<String?>(null)
    var busy by mutableStateOf(false)
        internal set
    var deleting by mutableStateOf(false)
        internal set

    private var store: SharedPreferences? = null
    private val scope = MainScope()

    internal fun start(context: Context) {
        store = context.getSharedPreferences("account", Context.MODE_PRIVATE)
        user = store?.getString(GUEST, null)?.let { runCatching { GameJson.decodeFromString(AppUser.serializer(), it) }.getOrNull() }
        if (!Backend.isConfigured) return
        show(FirebaseAuth.getInstance().currentUser)               // at once: the sign-in screen must not flash up at every start
        FirebaseAuth.getInstance().addAuthStateListener { show(it.currentUser) }
    }

    private fun show(account: FirebaseUser?) {
        if (account == null) { if (user?.isGuest == false) user = null; return }
        // The name she chose stays, also the one she typed as a guest. Otherwise only the first name of the account: her
        // family name, or a piece of her email address, is nobody's business at a table of strangers.
        val typed = user?.takeIf { it.isGuest && it.name != L("common.guest") }?.name
        val name = store?.getString(NAME + account.uid, null) ?: typed?.also { store?.edit { putString(NAME + account.uid, it) } } ?: NameRules.firstName(account.displayName.orEmpty())
        user = AppUser(account.uid, clean(name).ifEmpty { L("common.player") }, isGuest = false)
    }

    /** Names are shown to other people: no control characters, and short enough for the table. */
    fun clean(raw: String): String = raw.filter { !it.isISOControl() && it != '\u2028' && it != '\u2029' }.trim().let {
        if (it.codePointCount(0, it.length) > 24) it.substring(0, it.offsetByCodePoints(0, 24)).trim() else it
    }

    fun continueAsGuest(name: String) = keepGuest(AppUser("guest-" + UUID.randomUUID(), clean(name).ifEmpty { L("common.guest") }, isGuest = true))

    private fun keepGuest(guest: AppUser) {
        user = guest
        store?.edit { putString(GUEST, GameJson.encodeToString(AppUser.serializer(), guest)) }
    }

    fun rename(newName: String) {
        val u = user ?: return
        val name = clean(newName).ifEmpty { return }
        if (u.isGuest) keepGuest(u.copy(name = name)) else {
            user = u.copy(name = name)
            store?.edit { putString(NAME + u.uid, name) }
        }
    }

    // MARK: Google

    /** The phone's own account chooser. Null when the person changed their mind. */
    private suspend fun askGoogle(activity: Activity): AuthCredential? {
        // Without it (Google sign-in is not switched on in Firebase) she reads that it did not work; a button is never silent.
        val option = GetSignInWithGoogleOption.Builder(checkNotNull(Backend.googleClientId)).build()
        val answer = try {
            CredentialManager.create(activity).getCredential(activity, GetCredentialRequest.Builder().addCredentialOption(option).build())
        } catch (_: GetCredentialCancellationException) { return null }
        return GoogleAuthProvider.getCredential(GoogleIdTokenCredential.createFrom(answer.credential.data).idToken, null)
    }

    fun signInWithGoogle(activity: Activity) {
        if (busy) return
        busy = true
        scope.launch {
            try {
                askGoogle(activity)?.let { FirebaseAuth.getInstance().signInWithCredential(it).await() }
            } catch (_: Exception) { error = L("error.signIn") } finally { busy = false }
        }
    }

    fun signOut(context: Context) {
        store?.edit { remove(GUEST) }
        user = null
        if (!Backend.isConfigured) return
        FirebaseAuth.getInstance().signOut()
        val app = context.applicationContext
        scope.launch { runCatching { CredentialManager.create(app).clearCredentialState(ClearCredentialStateRequest()) } }
    }

    /**
     * Deletes the account. Firebase asks for a fresh sign-in first; then the online data goes (that still needs the
     * account), then the account itself, then what this phone keeps about it.
     */
    fun delete(activity: Activity) {
        if (deleting) return
        deleting = true
        scope.launch {
            try {
                val account = FirebaseAuth.getInstance().currentUser ?: return@launch
                account.reauthenticate(askGoogle(activity) ?: return@launch).await()
                RoomService().deleteUserData(account.uid)
                account.delete().await()
                store?.edit { remove(NAME + account.uid); remove(GUEST) }
                Blocked.clear()
                GameStore.clear()
                TableMemory.phone.forget()
                user = null
            } catch (_: Exception) { error = L("error.delete") } finally { deleting = false }
        }
    }

    private const val GUEST = "guestUser"
    private const val NAME = "displayNameOverride"
}
