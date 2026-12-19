package com.kaanavdan.branchops

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Firebase's own channel only makes a sound; high importance also drops down over other apps.
        // The id is also in AndroidManifest.xml. Importance cannot be changed later under the same id.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel("alerts", "Bildirimler", NotificationManager.IMPORTANCE_HIGH),
            )
        }
    }
}
