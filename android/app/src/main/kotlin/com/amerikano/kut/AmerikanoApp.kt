package com.amerikano.kut

import android.app.Application
import android.content.res.Configuration
import com.amerikano.kut.online.Backend
import com.amerikano.kut.online.TableMemory
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.session.Sound
import com.amerikano.kut.settings.AppSettings

class AmerikanoApp : Application() {
    override fun onCreate() {
        super.onCreate()
        AppSettings.load(this)
        GameStore.open(filesDir.resolve("current-game.json"))
        TableMemory.phone.load(filesDir.resolve("online-table.json"))
        Sound.load(this)
        Backend.start(this)
    }

    /** The phone's language (or the language chosen for this app in the phone's settings) has changed. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        AppSettings.applyLanguage(newConfig)
    }
}
