package com.amerikano.kut

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.LaunchedEffect
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowCompat
import com.amerikano.kut.game.tablesInSight
import com.amerikano.kut.screens.App
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.online.TableMemory
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.ui.AppScale

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        // All pages are light, also when the phone is set to dark: the clock stays dark on them. Above the green table it is white.
        val light = SystemBarStyle.light(Color.TRANSPARENT, Color.argb(0x80, 0x1B, 0x1B, 0x1B))
        enableEdgeToEdge(light, light)
        Feedback.attach(window.decorView)
        setContent {
            AppScale { App() }
            val onLight = tablesInSight == 0
            LaunchedEffect(onLight) {
                WindowCompat.getInsetsController(window, window.decorView).run { isAppearanceLightStatusBars = onLight; isAppearanceLightNavigationBars = onLight }
            }
        }
    }

    /** The app may be closed from here on without another word: what is waiting to be saved goes to the disk now. */
    override fun onStop() {
        super.onStop()
        GameStore.flush()
        TableMemory.phone.flush()
    }
}
