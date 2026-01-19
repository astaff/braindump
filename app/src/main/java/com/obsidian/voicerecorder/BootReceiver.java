package com.obsidian.voicerecorder;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;

public class BootReceiver extends BroadcastReceiver {
    
    @Override
    public void onReceive(Context context, Intent intent) {
        if (Intent.ACTION_BOOT_COMPLETED.equals(intent.getAction())) {
            // Check if recording was active before shutdown
            SharedPreferences prefs = context.getSharedPreferences("voice_recorder", Context.MODE_PRIVATE);
            boolean wasRecording = prefs.getBoolean("was_recording", false);
            
            if (wasRecording) {
                // Clear the flag
                prefs.edit().putBoolean("was_recording", false).apply();
                
                // Could auto-restart recording here if desired
                // For now, just ensure the app is available
            }
        }
    }
}
