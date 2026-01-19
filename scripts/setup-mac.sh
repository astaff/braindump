#!/bin/bash
# Voice Recorder - Mac Setup
# Run with: curl -sSL https://raw.githubusercontent.com/YOUR_USERNAME/voice-recorder/main/scripts/setup-mac.sh | bash

set -e

echo "🎙️ Voice Recorder Setup for Mac"
echo "================================"

# Install Homebrew if not present
if ! command -v brew &> /dev/null; then
    echo "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

# Install dependencies
echo "Installing dependencies..."
brew install --cask android-platform-tools 2>/dev/null || brew install android-platform-tools
brew install jq

# Install whisper.cpp for local transcription
echo "Setting up whisper.cpp..."
if [ ! -d "$HOME/whisper.cpp" ]; then
    git clone https://github.com/ggerganov/whisper.cpp.git "$HOME/whisper.cpp"
    cd "$HOME/whisper.cpp"
    make -j
    
    # Download large-v3 model (best for speech)
    bash ./models/download-ggml-model.sh large-v3
fi

# Setup vLLM for local LLM
echo ""
echo "📦 vLLM Setup (for local LLM inference)"
echo "========================================"

# Check if conda/mamba is installed
if command -v conda &> /dev/null; then
    echo "Creating vLLM environment..."
    conda create -n vllm python=3.11 -y 2>/dev/null || true
    conda activate vllm
    pip install vllm
elif command -v python3 &> /dev/null; then
    echo "Installing vLLM with pip..."
    pip3 install vllm --user
else
    echo "⚠️  Python 3 not found. Please install Python 3.11+ first."
fi

# Create launch script for vLLM with Qwen
cat > "$HOME/start-vllm.sh" << 'EOF'
#!/bin/bash
# Start vLLM server with Qwen model optimized for M4 Pro
# Uses AWQ quantization for better performance on Apple Silicon

# Best models for M4 Pro (ranked by quality/speed):
# 1. Qwen/Qwen2.5-72B-Instruct-AWQ - Best quality, needs 48GB+ RAM
# 2. Qwen/Qwen2.5-32B-Instruct-AWQ - Good balance, needs 24GB+ RAM  
# 3. Qwen/Qwen2.5-14B-Instruct-AWQ - Fast, needs 16GB+ RAM

MODEL="${VLLM_MODEL:-Qwen/Qwen2.5-32B-Instruct-AWQ}"

echo "Starting vLLM with $MODEL..."
echo "API will be available at http://localhost:8000/v1"

python -m vllm.entrypoints.openai.api_server \
    --model "$MODEL" \
    --dtype auto \
    --api-key "" \
    --host 0.0.0.0 \
    --port 8000 \
    --max-model-len 8192
EOF
chmod +x "$HOME/start-vllm.sh"

# Create convenience aliases
cat >> "$HOME/.zshrc" << 'EOF'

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
echo "Next steps:"
echo "1. Connect your Jelly Star via USB"
echo "2. Enable USB debugging on the phone"
echo "3. Download the APK from GitHub releases"
echo "4. Install with: adb install voice-recorder.apk"
echo "5. Run: vr-sync to sync recordings"
echo ""
echo "To start local LLM: vllm-start"
echo "To query transcripts: vr-query"
