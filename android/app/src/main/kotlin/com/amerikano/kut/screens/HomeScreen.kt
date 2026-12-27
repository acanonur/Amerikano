package com.amerikano.kut.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.amerikano.kut.game.Initial
import com.amerikano.kut.game.felt
import com.amerikano.kut.online.Account
import com.amerikano.kut.online.AppUser
import com.amerikano.kut.online.Backend
import com.amerikano.kut.online.RoomService
import com.amerikano.kut.online.TableMemory
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.AppDialog
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.CardFan
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.panel
import com.amerikano.kut.ui.softShadow
import com.amerikano.kut.ui.tappable

private enum class Ask { MENU, NAME }

@Composable
fun HomeScreen() {
    val user = Account.user ?: return
    val context = LocalContext.current
    val saved = GameStore.savedSummary
    val table = TableMemory.phone.open
    var ask by remember { mutableStateOf<Ask?>(null) }
    val close = { ask = null }
    DisposableEffect(user.uid) {
        if (Backend.isConfigured && !user.isGuest) TableMemory.phone.look(user.uid, RoomService())
        onDispose { TableMemory.phone.stopLooking() }
    }

    BoxWithConstraints(Modifier.fillMaxSize().background(Theme.canvas).safeDrawingPadding(), contentAlignment = Alignment.TopCenter) {
        // Smaller on a small phone: then every button is in sight, also with "Continue".
        val fan = if (maxHeight < 690.dp) 50.dp else 70.dp
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(M.gutter, M.l).widthIn(max = 528.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.l),
        ) {
            // A guest has only a name, so there is nothing to choose from (and nothing to sign out of).
            Profile(user) { ask = if (user.isGuest) Ask.NAME else Ask.MENU }
            Header(fan)
            Column(verticalArrangement = Arrangement.spacedBy(M.m)) {
                if (saved != null) AppButton(L("home.continue"), if (table != null) ButtonKind.SECONDARY else ButtonKind.READY, detail = L("common.handDetail", saved.handIndex + 1, L10n.contractPhrase(saved.contract))) {
                    GameStore.resume()?.let(Nav::play)
                }
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.xs)) {
                    AppButton(L("home.newGame"), if (saved != null || table != null) ButtonKind.SECONDARY else ButtonKind.PRIMARY, onClick = Nav::newGame)
                    Txt(L("home.newGameDetail"), Theme.label, Theme.inkSoft)
                }
                // Still sitting at a table that the phone had closed the app at: the same button is the way back, so nothing moves.
                if (table != null) AppButton(L("home.backToTable"), ButtonKind.READY, detail = L("home.backToTableDetail")) { Nav.goBack(table, user) }
                // Without the owner's online service (docs/RELEASE.md) the app simply does not offer it.
                else if (Backend.isConfigured) AppButton(L("home.online"), ButtonKind.SECONDARY) { Nav.open(Page.ONLINE) }
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(M.m)) {
                    AppButton(L("home.howTo"), ButtonKind.QUIET, Modifier.weight(1f).fillMaxHeight()) { Nav.open(Page.HOW_TO) }
                    AppButton(L("home.settings"), ButtonKind.QUIET, Modifier.weight(1f).fillMaxHeight()) { Nav.open(Page.SETTINGS) }
                }
            }
            Txt(L("home.fairness"), Theme.body, Theme.inkSoft, align = TextAlign.Center)
        }
    }

    when (ask) {
        null -> {}
        Ask.MENU -> AppDialog(user.name, onDismiss = close) {
            AppButton(L("home.rename"), ButtonKind.SECONDARY) { ask = Ask.NAME }
            AppButton(L("home.signOut"), ButtonKind.SECONDARY) { close(); Account.signOut(context) }
            AppButton(L("account.delete"), ButtonKind.DESTRUCTIVE) { close(); Nav.open(Page.DELETE_ACCOUNT) }
            AppButton(L("common.close"), ButtonKind.QUIET, onClick = close)
        }
        Ask.NAME -> AppDialog(L("home.rename"), onDismiss = close) {
            val name = rememberTextFieldState(user.name)
            val keep = { Account.rename(name.text.toString()); close() }
            Field(name, L("login.namePlaceholder"), onDone = keep)
            AppButton(L("common.ok"), ButtonKind.PRIMARY, onClick = keep)
            AppButton(L("common.cancel"), ButtonKind.QUIET, onClick = close)
        }
    }
    if (Nav.asksToReplace) {
        val stay = { Nav.asksToReplace = false }
        AppDialog(L("home.discardSaveTitle"), L("home.discardSaveBody"), stay) {
            AppButton(L("home.newGame"), ButtonKind.DANGER) { stay(); Nav.open(Page.NEW_GAME) }
            AppButton(L("common.cancel"), ButtonKind.QUIET, onClick = stay)
        }
    }
}

@Composable
private fun Profile(user: AppUser, onMenu: () -> Unit) = Row(
    Modifier.fillMaxWidth().heightIn(min = 72.dp).panel().padding(M.m), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.m),
) {
    Initial(user.name, 56.dp, Theme.accent, Theme.onAccent)
    FitText(user.name, Theme.bodyStrong, Theme.ink, Modifier.weight(1f), TextAlign.Start, least = 0.75f)
    val label = L(if (user.isGuest) "home.rename" else "settings.account")
    Box(
        Modifier.size(M.minTap).clip(RoundedCornerShape(M.radiusChip)).background(Theme.canvasDeep).tappable(onClick = onMenu).semantics { contentDescription = label }, contentAlignment = Alignment.Center,
    ) { Glyph(if (user.isGuest) Glyph.PENCIL else Glyph.MORE, 28.dp, Theme.ink) }
}

/** A piece of the card table: a fan of cards on green cloth, and the name of the game. */
@Composable
private fun Header(fan: Dp) = Column(
    Modifier.fillMaxWidth().softShadow(M.radiusTray, alpha = 0.18f, blur = 8.dp, down = 3.dp).clip(RoundedCornerShape(M.radiusTray)).felt().semantics(mergeDescendants = true) { }.padding(M.l),
    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.xs),
) {
    CardFan(fan)
    FitText(L("app.name"), Theme.display(38), Theme.onFelt)
    Txt(L("app.tagline"), Theme.body, Theme.onFelt, align = TextAlign.Center)
}
