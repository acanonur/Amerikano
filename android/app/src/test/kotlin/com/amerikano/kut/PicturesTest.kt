@file:OptIn(ExperimentalTestApi::class)

package com.amerikano.kut

import android.graphics.Bitmap
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasClickAction
import com.amerikano.kut.settings.AppLanguage
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.ui.onCutText
import org.junit.After
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * Draws every screen on several phones and tablets and looks for what must never happen: a text that is cut off, a button
 * that is too small or outside of the screen. The pictures are in build/pictures. One class per device, so they run side by side.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
abstract class PicturesTest(private val device: String, private val qualifiers: String, private val fontScale: Float = 1f, private val bars: Pair<Int, Int> = 24 to 24) {
    @Test fun turkish() = draw(AppLanguage.tr)
    @Test fun english() = draw(AppLanguage.en)

    @After fun clean() { onCutText = null }

    private fun draw(language: AppLanguage) {
        RuntimeEnvironment.setQualifiers("${language.name}-$qualifiers")
        RuntimeEnvironment.setFontScale(fontScale)
        AppSettings.choose(language)
        AppSettings.hasSeenTutorial = true
        val only = System.getenv("SCENES")?.split(",")
        val folder = File("build/pictures/$device-${language.name}").apply { mkdirs() }
        val complaints = LinkedHashSet<String>()
        val scenes = Scenes().run { shell + online + game }.filter { s -> only == null || only.any { s.name.startsWith(it) } }
        photograph(scenes, complaints, bars, { buttons() }) { name, picture ->
            File(folder, "$name.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        check(complaints.isEmpty()) { complaints.joinToString("\n", "$device ${language.name}:\n") }
    }

    /** Buttons that a finger would miss, and buttons that leave the screen. */
    private fun ComposeUiTest.buttons(): List<String> {
        val density = RuntimeEnvironment.getApplication().resources.displayMetrics.density
        val width = RuntimeEnvironment.getApplication().resources.displayMetrics.widthPixels
        return onAllNodes(hasClickAction()).fetchSemanticsNodes().mapNotNull { node ->
            val words = (node.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty() + node.config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text }).joinToString(" ")
            val w = node.size.width / density; val h = node.size.height / density
            val left = node.positionInRoot.x
            when {
                SemanticsActions.OnClick in node.config && (w < 47.5f || h < 47.5f) && !words.contains(Regex("[♠♥♦♣]|Joker")) -> "the button '$words' is only ${w.toInt()} × ${h.toInt()}"
                left < -1 || left + node.size.width > width + 1 -> "the button '$words' leaves the screen"
                else -> null
            }
        }
    }
}

/** A small, older phone: three buttons at the bottom take away even more of its height. */
class SmallPhoneTest : PicturesTest("small", "w360dp-h640dp-port-xhdpi", bars = 24 to 48)
/** Today's usual phone. */
class PhoneTest : PicturesTest("phone", "w411dp-h891dp-port-420dpi")
/** The setting many older people use: large letters. */
class LargeTextTest : PicturesTest("large-text", "w384dp-h854dp-port-xhdpi", fontScale = 1.3f)
class TabletTest : PicturesTest("tablet", "w800dp-h1280dp-port-hdpi")
class TabletWideTest : PicturesTest("tablet-wide", "w1280dp-h800dp-land-hdpi")
