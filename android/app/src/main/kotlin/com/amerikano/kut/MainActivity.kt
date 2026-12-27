package com.amerikano.kut

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import com.amerikano.kut.screens.App
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.ui.AppScale

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        Feedback.attach(window.decorView)
        setContent { AppScale { App() } }
    }

    /** The app may be closed from here on without another word: what is waiting to be saved goes to the disk now. */
    override fun onStop() {
        super.onStop()
        GameStore.flush()
    }
}
