package com.obsidian.voicerecorder;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Build;
import android.os.Environment;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.util.Log;

import androidx.core.app.NotificationCompat;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.RandomAccessFile;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

public class RecordingService extends Service {
    
    private static final String TAG = "RecordingService";
    private static final String CHANNEL_ID = "voice_recorder_channel";
    private static final int NOTIFICATION_ID = 1;
    
    public static final String ACTION_START = "com.obsidian.voicerecorder.START";
    public static final String ACTION_STOP = "com.obsidian.voicerecorder.STOP";
    
    // Audio config optimized for speech-to-text
    // 16kHz mono is ideal for Whisper and saves battery
    private static final int SAMPLE_RATE = 16000;
    private static final int CHANNEL_CONFIG = AudioFormat.CHANNEL_IN_MONO;
    private static final int AUDIO_FORMAT = AudioFormat.ENCODING_PCM_16BIT;
    
    private AudioRecord audioRecord;
    private Thread recordingThread;
    private volatile boolean isRecording = false;
    private static volatile boolean staticIsRecording = false;
    
    private PowerManager.WakeLock wakeLock;
    private File outputFile;
    private long recordingStartTime;
    private Handler timerHandler;
    private Runnable timerRunnable;
    
    public static boolean isRecording() {
        return staticIsRecording;
    }
    
    @Override
    public void onCreate() {
        super.onCreate();
        createNotificationChannel();
        
        timerHandler = new Handler(Looper.getMainLooper());
        timerRunnable = new Runnable() {
            @Override
            public void run() {
                if (isRecording) {
                    long elapsed = System.currentTimeMillis() - recordingStartTime;
                    String time = formatTime(elapsed);
                    
                    // Update notification
                    updateNotification(time);
                    
                    // Broadcast to activity
                    Intent intent = new Intent("com.obsidian.voicerecorder.TIMER_UPDATE");
                    intent.putExtra("time", time);
                    sendBroadcast(intent);
                    
                    timerHandler.postDelayed(this, 1000);
                }
            }
        };
    }
    
    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null) {
            return START_STICKY;
        }
        
        String action = intent.getAction();
        if (ACTION_START.equals(action)) {
            startRecording();
        } else if (ACTION_STOP.equals(action)) {
            stopRecording();
        }
        
        return START_STICKY; // Restart if killed
    }
    
    private void startRecording() {
        if (isRecording) {
            return;
        }
        
        // Acquire wake lock to keep CPU running
        acquireWakeLock();
        
        // Create output file
        outputFile = createOutputFile();
        if (outputFile == null) {
            Log.e(TAG, "Failed to create output file");
            stopSelf();
            return;
        }
        
        // Start foreground service
        startForeground(NOTIFICATION_ID, createNotification("00:00:00"));
        
        // Initialize audio recorder
        int bufferSize = AudioRecord.getMinBufferSize(SAMPLE_RATE, CHANNEL_CONFIG, AUDIO_FORMAT);
        bufferSize = Math.max(bufferSize, SAMPLE_RATE * 2); // At least 1 second buffer
        
        // Try headset first, fall back to mic
        int audioSource = hasHeadset() ? 
            MediaRecorder.AudioSource.MIC : // Headset mic when connected
            MediaRecorder.AudioSource.MIC;  // Phone mic otherwise
        
        try {
            audioRecord = new AudioRecord(
                audioSource,
                SAMPLE_RATE,
                CHANNEL_CONFIG,
                AUDIO_FORMAT,
                bufferSize
            );
            
            if (audioRecord.getState() != AudioRecord.STATE_INITIALIZED) {
                Log.e(TAG, "AudioRecord failed to initialize");
                stopSelf();
                return;
            }
        } catch (SecurityException e) {
            Log.e(TAG, "Permission denied", e);
            stopSelf();
            return;
        }
        
        isRecording = true;
        staticIsRecording = true;
        recordingStartTime = System.currentTimeMillis();
        
        // Start timer updates
        timerHandler.post(timerRunnable);
        
        // Start recording thread
        audioRecord.startRecording();
        recordingThread = new Thread(this::writeAudioData, "AudioRecorder");
        recordingThread.setPriority(Thread.MAX_PRIORITY);
        recordingThread.start();
        
        Log.i(TAG, "Recording started: " + outputFile.getAbsolutePath());
    }
    
    private boolean hasHeadset() {
        AudioManager audioManager = (AudioManager) getSystemService(Context.AUDIO_SERVICE);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            return audioManager.getDevices(AudioManager.GET_DEVICES_INPUTS).length > 1;
        }
        return audioManager.isWiredHeadsetOn();
    }
    
    private void writeAudioData() {
        byte[] buffer = new byte[SAMPLE_RATE]; // 0.5 second of audio
        FileOutputStream fos = null;
        long totalBytes = 0;
        
        try {
            fos = new FileOutputStream(outputFile);
            
            // Write WAV header placeholder (44 bytes)
            byte[] header = new byte[44];
            fos.write(header);
            
            while (isRecording) {
                int bytesRead = audioRecord.read(buffer, 0, buffer.length);
                if (bytesRead > 0) {
                    fos.write(buffer, 0, bytesRead);
                    totalBytes += bytesRead;
                }
            }
            
            fos.close();
            
            // Update WAV header with correct file size
            writeWavHeader(outputFile, totalBytes);
            
            Log.i(TAG, "Recording saved: " + outputFile.getAbsolutePath() + " (" + totalBytes + " bytes)");
            
        } catch (IOException e) {
            Log.e(TAG, "Error writing audio", e);
        } finally {
            if (fos != null) {
                try {
                    fos.close();
                } catch (IOException e) {
                    // Ignore
                }
            }
        }
    }
    
    private void writeWavHeader(File file, long totalAudioBytes) throws IOException {
        RandomAccessFile raf = new RandomAccessFile(file, "rw");
        
        int channels = 1;
        int bitsPerSample = 16;
        long byteRate = SAMPLE_RATE * channels * bitsPerSample / 8;
        int blockAlign = channels * bitsPerSample / 8;
        
        raf.seek(0);
        
        // RIFF header
        raf.writeBytes("RIFF");
        raf.writeInt(Integer.reverseBytes((int) (36 + totalAudioBytes)));
        raf.writeBytes("WAVE");
        
        // fmt subchunk
        raf.writeBytes("fmt ");
        raf.writeInt(Integer.reverseBytes(16)); // Subchunk1Size (16 for PCM)
        raf.writeShort(Short.reverseBytes((short) 1)); // AudioFormat (1 = PCM)
        raf.writeShort(Short.reverseBytes((short) channels));
        raf.writeInt(Integer.reverseBytes(SAMPLE_RATE));
        raf.writeInt(Integer.reverseBytes((int) byteRate));
        raf.writeShort(Short.reverseBytes((short) blockAlign));
        raf.writeShort(Short.reverseBytes((short) bitsPerSample));
        
        // data subchunk
        raf.writeBytes("data");
        raf.writeInt(Integer.reverseBytes((int) totalAudioBytes));
        
        raf.close();
    }
    
    private void stopRecording() {
        isRecording = false;
        staticIsRecording = false;
        
        timerHandler.removeCallbacks(timerRunnable);
        
        if (audioRecord != null) {
            try {
                audioRecord.stop();
                audioRecord.release();
            } catch (Exception e) {
                Log.e(TAG, "Error stopping audio record", e);
            }
            audioRecord = null;
        }
        
        if (recordingThread != null) {
            try {
                recordingThread.join(2000);
            } catch (InterruptedException e) {
                // Ignore
            }
            recordingThread = null;
        }
        
        releaseWakeLock();
        stopForeground(true);
        stopSelf();
        
        Log.i(TAG, "Recording stopped");
    }
    
    private File createOutputFile() {
        File dir;
        
        // Use app-specific directory (no permission needed on Android 10+)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            dir = new File(getExternalFilesDir(null), "recordings");
        } else {
            dir = new File(Environment.getExternalStorageDirectory(), "VoiceRecorder");
        }
        
        if (!dir.exists() && !dir.mkdirs()) {
            // Fallback to internal storage
            dir = new File(getFilesDir(), "recordings");
            if (!dir.exists()) {
                dir.mkdirs();
            }
        }
        
        String timestamp = new SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(new Date());
        return new File(dir, "recording_" + timestamp + ".wav");
    }
    
    private void acquireWakeLock() {
        if (wakeLock == null) {
            PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "VoiceRecorder::RecordingLock"
            );
            wakeLock.acquire(180 * 60 * 1000L); // 180 minutes max
        }
    }
    
    private void releaseWakeLock() {
        if (wakeLock != null && wakeLock.isHeld()) {
            wakeLock.release();
            wakeLock = null;
        }
    }
    
    private void createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(
                CHANNEL_ID,
                "Recording Service",
                NotificationManager.IMPORTANCE_LOW
            );
            channel.setDescription("Shows recording status");
            channel.setSound(null, null);
            
            NotificationManager manager = getSystemService(NotificationManager.class);
            manager.createNotificationChannel(channel);
        }
    }
    
    private Notification createNotification(String time) {
        Intent notificationIntent = new Intent(this, MainActivity.class);
        PendingIntent pendingIntent = PendingIntent.getActivity(
            this, 0, notificationIntent,
            PendingIntent.FLAG_IMMUTABLE
        );
        
        Intent stopIntent = new Intent(this, RecordingService.class);
        stopIntent.setAction(ACTION_STOP);
        PendingIntent stopPendingIntent = PendingIntent.getService(
            this, 0, stopIntent,
            PendingIntent.FLAG_IMMUTABLE
        );
        
        return new NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Recording")
            .setContentText(time)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentIntent(pendingIntent)
            .addAction(android.R.drawable.ic_media_pause, "Stop", stopPendingIntent)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build();
    }
    
    private void updateNotification(String time) {
        NotificationManager manager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        manager.notify(NOTIFICATION_ID, createNotification(time));
    }
    
    private String formatTime(long millis) {
        long seconds = millis / 1000;
        long minutes = seconds / 60;
        long hours = minutes / 60;
        return String.format(Locale.US, "%02d:%02d:%02d", hours, minutes % 60, seconds % 60);
    }
    
    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
    
    @Override
    public void onDestroy() {
        super.onDestroy();
        if (isRecording) {
            stopRecording();
        }
    }
}
