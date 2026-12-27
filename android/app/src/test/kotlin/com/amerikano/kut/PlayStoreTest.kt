@file:OptIn(ExperimentalTestApi::class)

package com.amerikano.kut

import android.graphics.Bitmap
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.unit.dp
import com.amerikano.kut.game.felt
import com.amerikano.kut.settings.AppLanguage
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.ui.CardFan
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.onCutText
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * Draws the pictures for the Google Play page: eight screens for phones and for tablets, and the wide picture that stands
 * above them, in both languages. They are in build/play-store; docs/store/PLAY_LISTING.md describes them under the same names.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PlayStoreTest {
    @Test fun phoneTurkish() = screens("phone", AppLanguage.tr)
    @Test fun phoneEnglish() = screens("phone", AppLanguage.en)
    @Test fun tabletTurkish() = screens("tablet", AppLanguage.tr)
    @Test fun tabletEnglish() = screens("tablet", AppLanguage.en)
    @Test fun bannerTurkish() = banner(AppLanguage.tr)
    @Test fun bannerEnglish() = banner(AppLanguage.en)

    @After fun clean() { onCutText = null }

    private val names = linkedMapOf(
        "27-table" to "01-table", "20-first-turn" to "02-first-turn", "25-tray" to "03-opening", "23-question" to "04-question",
        "31-result" to "05-result", "03-home-continue" to "06-home", "43-lobby-quick-host" to "07-random-table", "07-settings" to "08-settings",
    )

    private fun screens(device: String, language: AppLanguage) {
        val tablet = device == "tablet"
        prepare(language, if (tablet) "w720dp-h1280dp-port-xhdpi" else "w360dp-h780dp-port-xxhdpi")
        val all = Scenes().run { shell + online + game }.associateBy { it.name }
        draw(names.keys.map(all::getValue), "${language.name}/$device", if (tablet) 1440 to 2560 else 1080 to 2340)
    }

    private fun banner(language: AppLanguage) {
        prepare(language, "w512dp-h250dp-land-xhdpi")
        draw(listOf(Scene("feature-graphic", { Banner() })), language.name, 1024 to 500)
    }

    private fun prepare(language: AppLanguage, qualifiers: String) {
        RuntimeEnvironment.setQualifiers("${language.name}-$qualifiers")
        AppSettings.choose(language)
        AppSettings.hasSeenTutorial = true
    }

    private fun draw(scenes: List<Scene>, folder: String, size: Pair<Int, Int>) {
        val to = File("build/play-store/$folder").apply { mkdirs() }
        val complaints = ArrayList<String>()
        photograph(scenes, complaints) { scene, picture ->
            val file = File(to, "${names[scene] ?: scene}.png")
            val opaque = picture.copy(Bitmap.Config.ARGB_8888, true).apply { setHasAlpha(false) }     // Google takes no transparency
            file.outputStream().use { opaque.compress(Bitmap.CompressFormat.PNG, 100, it) }
            assertEquals(scene, size, opaque.width to opaque.height)
            assertEquals("$scene: a picture without transparency", 2, file.readBytes()[25].toInt())    // the kind of colour in the head of a PNG
        }
        assertEquals("", complaints.joinToString("\n"))
    }
}

/** The same piece of the card table as at the top of the app's own first page. */
@Composable
private fun Banner() = Column(
    Modifier.fillMaxSize().felt().padding(8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
) {
    CardFan(118.dp)
    FitText(L("app.name"), Theme.display(54), Theme.onFelt)
    FitText(L("app.tagline"), Theme.headline, Theme.onFelt)
}
