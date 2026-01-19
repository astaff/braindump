#!/bin/bash
# Voice Recorder - Linux/Omarchy Setup
# Run with: curl -sSL https://raw.githubusercontent.com/YOUR_USERNAME/voice-recorder/main/scripts/setup-linux.sh | bash

set -e

echo "🎙️ Voice Recorder Setup for Linux"
echo "=================================="

# Detect package manager
if command -v apt &> /dev/null; then
    PKG_MANAGER="apt"
    INSTALL_CMD="sudo apt install -y"
elif command -v pacman &> /dev/null; then
    PKG_MANAGER="pacman"
    INSTALL_CMD="sudo pacman -S --noconfirm"
elif command -v dnf &> /dev/null; then
    PKG_MANAGER="dnf"
    INSTALL_CMD="sudo dnf install -y"
else
    echo "Unknown package manager"
    exit 1
fi

# Install dependencies
echo "Installing dependencies..."
case $PKG_MANAGER in
    apt)
        sudo apt update
        $INSTALL_CMD android-tools-adb jq ffmpeg python3-pip git
        ;;
    pacman)
        $INSTALL_CMD android-tools jq ffmpeg python-pip git
        ;;
    dnf)
        $INSTALL_CMD android-tools jq ffmpeg python3-pip git
        ;;
esac

# Install whisper.cpp
echo "Setting up whisper.cpp..."
if [ ! -d "$HOME/whisper.cpp" ]; then
    git clone https://github.com/ggerganov/whisper.cpp.git "$HOME/whisper.cpp"
    cd "$HOME/whisper.cpp"
    make -j$(nproc)
    bash ./models/download-ggml-model.sh large-v3
fi

# Setup vLLM
echo "Installing vLLM..."
pip3 install vllm --user

# Create launch script
cat > "$HOME/start-vllm.sh" << 'EOF'
#!/bin/bash
MODEL="${VLLM_MODEL:-Qwen/Qwen2.5-32B-Instruct-AWQ}"
echo "Starting vLLM with $MODEL..."
python3 -m vllm.entrypoints.openai.api_server \
    --model "$MODEL" \
    --dtype auto \
    --host 0.0.0.0 \
    --port 8000
EOF
chmod +x "$HOME/start-vllm.sh"

# Add aliases to bashrc
cat >> "$HOME/.bashrc" << 'EOF'

# Voice Recorder aliases
alias vr-sync="$HOME/voice-recorder/scripts/sync-transcribe.sh sync"
alias vr-transcribe="$HOME/voice-recorder/scripts/sync-transcribe.sh transcribe"
alias vr-all="$HOME/voice-recorder/scripts/sync-transcribe.sh all"
alias vr-query="$HOME/voice-recorder/scripts/sync-transcribe.sh query"
alias vllm-start="$HOME/start-vllm.sh"
EOF

echo ""
echo "✅ Setup complete!"
echo ""
echo "Run 'source ~/.bashrc' to load aliases"
echo "Then: vr-sync, vr-transcribe, vr-all, vr-query"
