#!/bin/bash
# One-liner APK installation
# Usage: curl -sSL https://raw.githubusercontent.com/YOUR_USERNAME/voice-recorder/main/scripts/install.sh | bash

set -e

REPO="YOUR_USERNAME/voice-recorder"
APK_NAME="app-debug.apk"

echo "🎙️ Voice Recorder Installer"
echo "============================"

# Check for ADB
if ! command -v adb &> /dev/null; then
    echo "❌ ADB not found"
    echo ""
    echo "Install with:"
    echo "  Mac:   brew install android-platform-tools"
    echo "  Linux: sudo apt install android-tools-adb"
    exit 1
fi

# Check for connected device
DEVICE=$(adb devices | grep -v "List" | grep "device$" | head -1 | cut -f1)
if [ -z "$DEVICE" ]; then
    echo "❌ No Android device connected"
    echo ""
    echo "1. Enable USB debugging on your phone"
    echo "2. Connect via USB"
    echo "3. Authorize the computer when prompted"
    exit 1
fi

echo "✓ Found device: $DEVICE"

# Download latest APK
echo "📥 Downloading APK..."
DOWNLOAD_URL="https://github.com/$REPO/releases/latest/download/$APK_NAME"
curl -L "$DOWNLOAD_URL" -o "/tmp/$APK_NAME"

# Install
echo "📲 Installing..."
adb install -r "/tmp/$APK_NAME"

# Cleanup
rm "/tmp/$APK_NAME"

echo ""
echo "✅ Installation complete!"
echo ""
echo "Next steps:"
echo "1. Open 'Voice Recorder' on your phone"
echo "2. Grant microphone permission"
echo "3. Disable battery optimization when prompted"
echo "4. Start recording!"
