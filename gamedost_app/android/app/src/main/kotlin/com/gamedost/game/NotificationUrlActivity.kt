package com.gamedost.game

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle

class NotificationUrlActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        var rawUrl = intent?.getStringExtra("url")
            ?: intent?.getStringExtra("link")
            ?: ""
        rawUrl = rawUrl.trim()

        if (rawUrl.isNotEmpty()) {
            if (!rawUrl.contains("://")) {
                rawUrl = "https://$rawUrl"
            }
            try {
                val browserIntent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUrl)).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(browserIntent)
                finish()
                return
            } catch (_: Exception) {
            }
        }

        try {
            val mainIntent = Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            startActivity(mainIntent)
        } catch (_: Exception) {
        }
        finish()
    }
}
