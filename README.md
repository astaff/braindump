# 🎙️ Voice Recorder for Obsidian

Minimal Android voice recorder optimized for Jelly Star and small screen devices. Records reliably with screen off, syncs to Obsidian, transcribes with Whisper, and queries with local LLM.

## Features

- **Reliable background recording** - Foreground service with wake lock survives screen off, battery saver, and device sleep
- **Optimized for STT** - 16kHz mono WAV, perfect for Whisper transcription
- **3-hour recording** - Supports up to 180 minutes continuous recording
- **Headset support** - Automatically uses headset mic when connected
- **Obsidian integration** - Syncs recordings and creates markdown notes
- **Local LLM** - Query transcripts with vLLM + Qwen

## Quick Start (30 minutes)

### Step 1: Install ADB (2 min)

**Mac:**
```bash
brew install android-platform-tools
```

**Linux:**
```bash
sudo apt install android-tools-adb  # Debian/Ubuntu
sudo pacman -S android-tools         # Arch
```

### Step 2: Build & Install APK (5 min)

**Option A: Download from GitHub Releases**
```bash
# After pushing to GitHub, download from releases page
curl -L https://github.com/YOUR_USERNAME/voice-recorder/releases/latest/download/app-debug.apk -o voice-recorder.apk
adb install voice-recorder.apk
```

**Option B: Build locally**
```bash
git clone https://github.com/YOUR_USERNAME/voice-recorder.git
cd voice-recorder
chmod +x gradlew
./gradlew assembleDebug
adb install app/build/outputs/apk/debug/app-debug.apk
```

### Step 3: Configure Phone (3 min)

1. **Enable USB debugging**: Settings → About Phone → Tap "Build number" 7x → Developer Options → USB Debugging ON
2. **Disable battery optimization**: Settings → Battery → Voice Recorder → Don't optimize
3. **Grant permissions**: Open app, allow microphone permission, allow "ignore battery optimizations"

### Step 4: Setup Mac/Linux (5 min)

**Mac:**
```bash
curl -sSL https://raw.githubusercontent.com/YOUR_USERNAME/voice-recorder/main/scripts/setup-mac.sh | bash
source ~/.zshrc
```

**Linux:**
```bash
curl -sSL https://raw.githubusercontent.com/YOUR_USERNAME/voice-recorder/main/scripts/setup-linux.sh | bash
source ~/.bashrc
```

### Step 5: Configure Obsidian Vault (2 min)

```bash
export OBSIDIAN_VAULT="$HOME/your-obsidian-vault"
echo 'export OBSIDIAN_VAULT="$HOME/your-obsidian-vault"' >> ~/.zshrc
```

### Step 6: Start vLLM (5 min first time)

```bash
# Start local LLM server (downloads model on first run)
vllm-start

# Or with specific model:
VLLM_MODEL="Qwen/Qwen2.5-14B-Instruct-AWQ" vllm-start  # Smaller, faster
```

## Usage

### Record
1. Open Voice Recorder on phone
2. Tap the green **● REC** button
3. Phone can be locked/screen off - recording continues
4. Tap red **■ STOP** when done

### Sync & Transcribe
```bash
# Connect phone via USB, then:
vr-sync        # Pull recordings from phone
vr-transcribe  # Transcribe with Whisper
vr-all         # Sync + transcribe + summarize

# Interactive query mode
vr-query
```

### Manual Sync (without scripts)
```bash
# Pull recordings
adb pull /storage/emulated/0/Android/data/com.obsidian.voicerecorder/files/recordings/ ~/obsidian-vault/recordings/
```

## File Structure in Obsidian

```
your-vault/
├── recordings/
│   ├── recording_20250119_143052.wav
│   └── recording_20250119_160312.wav
└── transcripts/
    ├── recording_20250119_143052.md
    └── recording_20250119_160312.md
```

Each transcript looks like:
```markdown
---
type: voice-note
date: 2025-01-19 14:30:52
audio: [[recordings/recording_20250119_143052.wav]]
tags: [voice-note, transcript]
---

# Voice Note - 2025-01-19 14:30:52

## Transcript

[Your transcribed text here]

## Summary

[LLM-generated summary]
```

## Recommended vLLM Models for M4 Pro

| Model | RAM Needed | Quality | Speed |
|-------|------------|---------|-------|
| Qwen/Qwen2.5-72B-Instruct-AWQ | 48GB+ | ⭐⭐⭐⭐⭐ | Slow |
| Qwen/Qwen2.5-32B-Instruct-AWQ | 24GB+ | ⭐⭐⭐⭐ | Medium |
| Qwen/Qwen2.5-14B-Instruct-AWQ | 16GB+ | ⭐⭐⭐ | Fast |

## Troubleshooting

### Recording stops when screen off
- Disable battery optimization for the app
- Enable "Don't optimize" in Battery settings
- Grant "Request ignore battery optimizations" permission

### ADB can't find device
```bash
adb kill-server
adb start-server
adb devices
```
Make sure USB debugging is enabled and you've authorized the computer.

### Transcription fails
```bash
# Check whisper.cpp installation
ls ~/whisper.cpp/main
ls ~/whisper.cpp/models/ggml-large-v3.bin

# Rebuild if needed
cd ~/whisper.cpp && make clean && make -j
```

### vLLM out of memory
Use a smaller model:
```bash
VLLM_MODEL="Qwen/Qwen2.5-7B-Instruct-AWQ" vllm-start
```

## CI/CD

Push to GitHub with a tag to create a release:
```bash
git tag v1.0.0
git push origin v1.0.0
```

GitHub Actions will build the APK and attach it to the release.

## License

MIT
