package com.amerikano.kut.screens

import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.InputTransformation
import androidx.compose.foundation.text.input.placeCursorAtEnd
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.amerikano.core.LobbyPolicy
import com.amerikano.kut.game.FirstWideEnough
import com.amerikano.kut.online.Account
import com.amerikano.kut.online.AppUser
import com.amerikano.kut.online.Backend
import com.amerikano.kut.online.Lobby
import com.amerikano.kut.online.Room
import com.amerikano.kut.online.RoomService
import com.amerikano.kut.online.Seat
import com.amerikano.kut.online.TableService
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.AppDialog
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.ChoiceRow
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Message
import com.amerikano.kut.ui.ShellScreen
import com.amerikano.kut.ui.ShellSection
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.panel
import com.amerikano.kut.ui.tappable
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

private enum class Way { CREATE, JOIN }

/** "Play online": strangers at a random table, or friends with a code. */
@Composable
fun OnlineScreen(onBack: () -> Unit, onLobby: (Lobby) -> Unit) {
    val user = Account.user ?: return
    // A guest signs in right here. As soon as that has worked, the tables appear in the same place.
    if (user.isGuest) return ShellScreen(L("online.title"), onBack) {
        Column(Modifier.fillMaxWidth().panel().padding(M.l), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.l)) {
            Txt(L("online.needLogin"), Theme.body, Theme.ink, align = TextAlign.Center)
            GoogleButton()
            if (Account.busy) Busy(L("common.loading"))
            TermsNote()
        }
        Account.error?.let { text -> Message(L("login.errorTitle"), text) { Account.error = null } }
    }

    val scope = rememberCoroutineScope()
    val service = remember { RoomService() }
    var way by remember { mutableStateOf<Way?>(null) }
    val code = rememberTextFieldState()
    var config by remember { mutableStateOf(LobbyPolicy.quickConfig) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    fun goTo(find: suspend TableService.(AppUser) -> Room) {
        if (busy) return
        busy = true
        scope.launch {
            try { Lobby.sitDown(scope, service, user) { find(user) }?.let { onLobby(Lobby(it, user, service)) } } catch (e: CancellationException) { throw e } catch (e: Exception) { error = Backend.explain(e) } finally { busy = false }
        }
    }

    ShellScreen(L("online.title"), onBack) {
        if (busy) Busy(L("common.loading"))
        // The main way in: sit down at a table with people you do not know. Nothing to set up.
        Way(L("online.quick"), ButtonKind.PRIMARY, L("online.quickDetail")) { goTo { quickMatch(it) } }
        Way(L("online.createRoom"), ButtonKind.SECONDARY, L("online.createDetail")) { way = if (way == Way.CREATE) null else Way.CREATE }
        if (way == Way.CREATE) {
            ShellSection(L("newgame.length")) { GameLength(config) { config = it } }
            RuleOptions(config) { config = it }
            // Four seats to begin with; in the lobby the host decides how many computers sit with them.
            AppButton(L("online.openTable"), ButtonKind.PRIMARY) { goTo { createRoom(it, config, LobbyPolicy.quickTableSize, isPublic = false, quick = false) } }
        }
        Way(L("online.joinRoom"), ButtonKind.SECONDARY, null) { way = if (way == Way.JOIN) null else Way.JOIN }
        if (way == Way.JOIN) ShellSection(L("online.code")) {
            val ready = code.text.length >= 5
            val join = { if (ready) goTo { joinRoom(code.text.toString(), it) } }
            AboveKeyboard(ready) {
                Field(code, L("online.code"), style = Theme.display(30), capitals = true, input = onlyCode, onDone = join)
                // Never a dead button: it appears once the code is long enough to try.
                if (ready) AppButton(L("online.joinRoom"), ButtonKind.PRIMARY, onClick = join)
            }
        }
    }
    error?.let { text -> Message(text, null) { error = null } }
}

/** Table codes: capital letters and digits. */
private val onlyCode = InputTransformation {
    val text = asCharSequence().toString()
    val clean = LobbyPolicy.tableCode(text)
    if (clean != text) { replace(0, length, clean); placeCursorAtEnd() }
}

@Composable
private fun Way(title: String, kind: ButtonKind, detail: String?, onClick: () -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(M.xs)) {
    AppButton(title, kind, onClick = onClick)
    if (detail != null) Txt(detail, Theme.label, Theme.inkSoft)
}

// MARK: Before the first card

@Composable
fun LobbyScreen(lobby: Lobby, onStart: (GameSession) -> Unit, onBack: () -> Unit) {
    val room = lobby.room
    var reporting by remember { mutableStateOf<Seat?>(null) }
    var thanks by remember { mutableStateOf(false) }
    val view = LocalView.current
    DisposableEffect(view) { view.keepScreenOn = true; onDispose { view.keepScreenOn = false } }
    LaunchedEffect(lobby.started) { lobby.started?.let(onStart) }
    LaunchedEffect(lobby.closed) { if (lobby.closed) onBack() }
    // Alone at a table for friends: without her it is gone, and nobody can come with the code she has just sent. So she is asked first.
    var closing by remember { mutableStateOf(false) }
    val leave = { if (lobby.isHost && !room.quick && room.people.size == 1) closing = true else onBack() }
    BackHandler(onBack = leave)

    // The host's one big button. A table always has 3 to 5 seats, so the game can always start.
    val footer: @Composable () -> Unit = {
        if (lobby.starting) Box(Modifier.panel().padding(M.l)) { Busy(L("online.startingNow")) }
        else AppButton(L(if (room.quick) "online.startNow" else "online.start"), if (room.quick) ButtonKind.SECONDARY else ButtonKind.PRIMARY) { lobby.start() }
    }
    ShellScreen(L(if (room.quick) "online.quickLobby" else "online.lobby"), leave, footer = if (lobby.isHost) footer else null) {
        // What matters most comes first: on a phone the lower part of a long page is out of sight.
        if (room.quick) Searching(lobby) else { Code(room); Computers(lobby) }
        ShellSection(L("online.players", room.people.size, room.maxPlayers)) {
            Column(verticalArrangement = Arrangement.spacedBy(M.s)) {
                for (seat in room.people) Person(lobby.name(seat), isMe = seat.uid == lobby.user.uid, isHost = seat.uid == room.hostUid && !room.quick) { reporting = seat }
                repeat(lobby.emptySeats) { EmptySeat(L(if (room.quick) "online.waitingPlayer" else "common.computer")) }
            }
        }
        // The host of a random table has "Start Now" pinned here and "Back" above: a third button would only be half hidden.
        if (!(room.quick && lobby.isHost)) AppButton(L("online.leave"), ButtonKind.DESTRUCTIVE, onClick = leave)
    }

    reporting?.let { seat ->
        AppDialog(L("report.title"), L("report.body", lobby.name(seat)), { reporting = null }) {
            AppButton(L("report.confirm"), ButtonKind.DANGER) { lobby.report(seat); reporting = null; thanks = true }
            AppButton(L("common.cancel"), ButtonKind.QUIET) { reporting = null }
        }
    }
    if (thanks) Message(L("report.thanksTitle"), L("report.thanksBody")) { thanks = false }
    if (closing) AppDialog(L("online.closeTitle"), L("online.closeBody"), { closing = false }) {
        AppButton(L("online.closeStay"), ButtonKind.SECONDARY) { closing = false }
        AppButton(L("online.close"), ButtonKind.DANGER, onClick = onBack)
    }
    lobby.error?.let { text -> Message(text, null) { lobby.error = null } }
}

/** Random table: what is happening and when the game starts. */
@Composable
private fun Searching(lobby: Lobby) = ShellSection(L("online.searching")) {
    val left = lobby.secondsLeft
    Busy(if (lobby.starting || left == 0) L("online.startingNow") else if (left != null) L("online.startsIn", left) else L("common.loading"))
    Txt(L("online.quickExplain"), Theme.body, Theme.inkSoft)
    Txt(L10n.rulesLine(lobby.room.config), Theme.label, Theme.inkSoft)
}

/** Friends: the code to send, and the rules. */
@Composable
private fun Code(room: Room) {
    val context = LocalContext.current
    val spoken = L("online.code") + " " + room.code.toList().joinToString(" ")
    ShellSection(L("online.code")) {
        FitText(room.code, Theme.display(44).copy(letterSpacing = 6.sp), Theme.ink, Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken })
        AppButton(L("online.share"), ButtonKind.SECONDARY) {
            val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, L("online.shareText", room.code))
            runCatching { context.startActivity(Intent.createChooser(send, null)) }
        }
        Txt(L10n.rulesLine(room.config), Theme.body, Theme.inkSoft)
    }
}

/** The host chooses how many computers sit with the people; the others see what was chosen. */
@Composable
private fun Computers(lobby: Lobby) {
    val people = lobby.room.people.size
    val composition = L("online.composition", people, lobby.emptySeats)
    if (lobby.isHost) ShellSection(L("online.computers")) {
        ChoiceRow(LobbyPolicy.botOptions(people).map { it to "$it" }, lobby.emptySeats, onChange = lobby::setComputers)
        Txt(composition, Theme.body, Theme.inkSoft)
    } else Column(Modifier.fillMaxWidth().panel().padding(M.l), verticalArrangement = Arrangement.spacedBy(M.s)) {
        Busy(L("online.waitHost"))
        Txt(composition, Theme.body, Theme.inkSoft)
    }
}

/** Names are visible to strangers, so every other person can be reported and blocked. */
@Composable
private fun Person(name: String, isMe: Boolean, isHost: Boolean, onReport: () -> Unit) = Row(
    Modifier.fillMaxWidth().heightIn(min = M.buttonSecondary).background(Theme.canvas, RoundedCornerShape(M.radiusChip)).padding(horizontal = M.m, vertical = M.xs),
    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s),
) {
    val spoken = listOfNotNull(name, if (isMe) L("common.you") else null, if (isHost) L("online.host") else null).joinToString(", ")
    @Composable fun Tags() {
        if (isMe) Txt(L("common.you"), Theme.label, Theme.inkSoft, maxLines = 1)
        if (isHost) Txt(L("online.host"), Theme.label, Theme.primary, maxLines = 1)
    }
    // Below a long name there is more room for the rest than beside it.
    Box(Modifier.weight(1f).clearAndSetSemantics { contentDescription = spoken }) {
        FirstWideEnough({
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s)) { Txt(name, Theme.bodyStrong, Theme.ink, maxLines = 1); Tags() }
        }, {
            Column { FitText(name, Theme.bodyStrong, Theme.ink, align = TextAlign.Start, least = 0.6f); Row(horizontalArrangement = Arrangement.spacedBy(M.s)) { Tags() } }
        })
    }
    if (!isMe) {
        val label = L("report.menuLabel", name)
        Box(Modifier.heightIn(min = M.minTap).tappable(onClick = onReport).clearAndSetSemantics { contentDescription = label; role = Role.Button; onClick { onReport(); true } }, contentAlignment = Alignment.Center) {
            Box(Modifier.heightIn(min = 44.dp).background(Theme.canvasDeep, RoundedCornerShape(M.radiusChip)).padding(horizontal = M.m), contentAlignment = Alignment.Center) {
                Txt(L("report.action"), Theme.label, Theme.ink, maxLines = 1)
            }
        }
    }
}

/** At a random table somebody may still come; at a table of friends a computer sits there. */
@Composable
private fun EmptySeat(text: String) = Box(
    Modifier.fillMaxWidth().heightIn(min = M.buttonSecondary).drawBehind {
        drawRoundRect(Theme.line, cornerRadius = CornerRadius(M.radiusChip.toPx()), style = Stroke(2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))))
    }.padding(horizontal = M.m),
    contentAlignment = Alignment.CenterStart,
) { Txt(text, Theme.body, Theme.inkSoft) }
