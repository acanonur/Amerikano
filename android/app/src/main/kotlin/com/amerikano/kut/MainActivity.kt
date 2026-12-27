package com.amerikano.kut

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.ui.AppScale
import com.amerikano.kut.ui.Logo
import androidx.compose.ui.unit.dp

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        Feedback.attach(window.decorView)
        setContent { AppScale { Logo(160.dp) } }
    }
}
