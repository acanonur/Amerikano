package com.amerikano.kut.screens

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import com.amerikano.kut.R
import com.amerikano.kut.online.Account
import com.amerikano.kut.online.Backend
import com.amerikano.kut.text.L
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.AppDialog
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Logo
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.ShellScreen
import com.amerikano.kut.ui.ShellSection
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.panel
import com.amerikano.kut.ui.tappable
import com.amerikano.kut.ui.tightLogo

/** The first screen: a name is enough. An account is only needed for online tables. */
@Composable
fun LoginScreen() {
    val name = rememberTextFieldState()
    val enter = { Account.continueAsGuest(name.text.toString()) }
    BoxWithConstraints(Modifier.fillMaxSize().background(Theme.canvas), contentAlignment = Alignment.TopCenter) {
        // On a low screen the picture is smaller: then the terms are in sight before she signs in.
        val low = maxHeight < 700.dp * LocalDensity.current.fontScale
        Column(
            Modifier.safeDrawingPadding().verticalScroll(rememberScrollState()).padding(M.gutter, M.l).widthIn(max = 488.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.m),
        ) {
            Column(Modifier.semantics(mergeDescendants = true) { }.padding(bottom = M.m), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.xs)) {
                Logo(if (low) 110.dp else 150.dp, Modifier.tightLogo())
                FitText(L("app.name"), Theme.display(), Theme.primary)
                Txt(L("app.subtitle"), Theme.body, Theme.inkSoft, align = TextAlign.Center)
                Txt(L("app.tagline"), Theme.body, Theme.inkSoft, align = TextAlign.Center)
            }
            if (Backend.isConfigured && Backend.googleClientId != null) {
                GoogleButton()
                Row(Modifier.clearAndSetSemantics { }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.m)) {
                    Box(Modifier.weight(1f).height(2.dp).background(Theme.line))
                    Txt(L("login.or"), Theme.body, Theme.inkSoft)
                    Box(Modifier.weight(1f).height(2.dp).background(Theme.line))
                }
            }
            AboveKeyboard {
                Field(name, L("login.namePlaceholder"), onDone = enter)
                AppButton(L("login.guest"), if (Backend.isConfigured) ButtonKind.QUIET else ButtonKind.PRIMARY, onClick = enter)
            }
            Txt(L("login.guestNote"), Theme.body, Theme.inkSoft, align = TextAlign.Center)
            TermsNote(Modifier.padding(top = M.s))
            if (Account.busy) Busy(L("common.loading"))
        }
    }
    Account.error?.let { text -> Message(L("login.errorTitle"), text) { Account.error = null } }
}

/**
 * "Continue with Google", on the first screen and wherever a guest wants to play online. It has to look as Google asks
 * (https://developers.google.com/identity/branding-guidelines): the "G" in its own colours on white, a grey frame, dark letters.
 */
@Composable
fun GoogleButton() {
    val context = LocalContext.current
    AppButton(ButtonKind.GOOGLE, Modifier.fillMaxWidth(), onClick = { context.activity()?.let(Account::signInWithGoogle) }) { color ->
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.m)) {
            Image(painterResource(R.drawable.google_g), contentDescription = null, Modifier.size(28.dp))
            FitText(L("login.google"), Theme.buttonPlain, color)
        }
    }
}

/** The terms are accepted before signing in: both stores ask for that when strangers meet. It stands next to every sign-in button. */
@Composable
fun TermsNote(modifier: Modifier = Modifier) = Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
    val links = LocalUriHandler.current
    Txt(L("login.terms"), Theme.label, Theme.inkSoft, align = TextAlign.Center)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(M.xl, Alignment.CenterHorizontally)) {
        for ((key, page) in listOf("settings.terms" to Links.TERMS, "settings.privacy" to Links.PRIVACY))
            Box(Modifier.heightIn(min = M.minTap).tappable { runCatching { links.openUri(page) } }, contentAlignment = Alignment.Center) {
                Txt(L(key), Theme.label.copy(textDecoration = TextDecoration.Underline), Theme.primary)
            }
    }
}

@Composable
fun Message(title: String, text: String?, onClose: () -> Unit) = AppDialog(title, text, onClose) { AppButton(L("common.ok"), ButtonKind.PRIMARY, onClick = onClose) }

/**
 * Two steps on purpose: she confirms what will be deleted, then she shows Google once more that it is her (Firebase needs
 * that before it deletes an account). Afterwards the app is back at the first screen by itself.
 */
@Composable
fun DeleteAccountScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    var asking by remember { mutableStateOf(false) }
    var sure by remember { mutableStateOf(false) }
    BackHandler(Account.deleting) { }
    ShellScreen(L("account.delete"), if (Account.deleting) null else onBack) {
        ShellSection(L("account.deleteTitle")) { Txt(L("account.deleteBody"), Theme.body, Theme.ink) }
        when {
            Account.deleting -> Box(Modifier.panel().padding(M.l)) { Busy(L("account.deleting")) }
            sure -> Column(Modifier.fillMaxWidth().panel().padding(M.l), verticalArrangement = Arrangement.spacedBy(M.m)) {
                Txt(L("account.verifyGoogle"), Theme.bodyStrong, Theme.ink)
                AppButton(L("account.verifyGoogleButton"), ButtonKind.DANGER) { context.activity()?.let(Account::delete) }
            }
            else -> AppButton(L("account.delete"), ButtonKind.DANGER) { asking = true }
        }
    }
    if (asking) AppDialog(L("account.deleteTitle"), L("account.deleteBody"), { asking = false }) {
        AppButton(L("account.deleteConfirm"), ButtonKind.DANGER) { asking = false; sure = true }
        AppButton(L("common.cancel"), ButtonKind.QUIET) { asking = false }
    }
    Account.error?.let { text -> Message(L("account.failedTitle"), text) { Account.error = null } }
}
