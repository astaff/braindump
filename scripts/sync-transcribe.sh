#!/bin/bash
# Voice Recorder Sync & Transcribe
# Syncs recordings from Android to Obsidian vault and transcribes with Whisper

set -e

# Configuration - EDIT THESE
OBSIDIAN_VAULT="${OBSIDIAN_VAULT:-$HOME/obsidian-vault}"
RECORDINGS_DIR="$OBSIDIAN_VAULT/recordings"
TRANSCRIPTS_DIR="$OBSIDIAN_VAULT/transcripts"
VLLM_ENDPOINT="${VLLM_ENDPOINT:-http://localhost:8000/v1}"
VLLM_MODEL="${VLLM_MODEL:-Qwen/Qwen2.5-72B-Instruct-AWQ}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() { echo -e "${GREEN}[$(date +%H:%M:%S)]${NC} $1"; }
warn() { echo -e "${YELLOW}[$(date +%H:%M:%S)]${NC} $1"; }
error() { echo -e "${RED}[$(date +%H:%M:%S)]${NC} $1"; }

# Create directories
mkdir -p "$RECORDINGS_DIR" "$TRANSCRIPTS_DIR"

# Find connected Android device
find_device() {
    if ! command -v adb &> /dev/null; then
        error "ADB not found. Install with: brew install android-platform-tools"
        exit 1
    fi
    
    DEVICE=$(adb devices | grep -v "List" | grep "device$" | head -1 | cut -f1)
    if [ -z "$DEVICE" ]; then
        error "No Android device connected"
        exit 1
    fi
    log "Found device: $DEVICE"
}

# Sync recordings from device
sync_recordings() {
    log "Syncing recordings from device..."
    
    # Try app-specific directory first (Android 10+)
    REMOTE_DIR="/storage/emulated/0/Android/data/com.obsidian.voicerecorder/files/recordings"
    
    # Check if directory exists
    if ! adb shell "ls $REMOTE_DIR" &> /dev/null; then
        # Try legacy path
        REMOTE_DIR="/storage/emulated/0/VoiceRecorder"
        if ! adb shell "ls $REMOTE_DIR" &> /dev/null; then
            warn "No recordings found on device"
            return 0
        fi
    fi
    
    # List and pull recordings
    FILES=$(adb shell "ls $REMOTE_DIR/*.wav 2>/dev/null" | tr -d '\r')
    
    if [ -z "$FILES" ]; then
        warn "No WAV files found"
        return 0
    fi
    
    for FILE in $FILES; do
        BASENAME=$(basename "$FILE")
        if [ ! -f "$RECORDINGS_DIR/$BASENAME" ]; then
            log "Pulling: $BASENAME"
            adb pull "$FILE" "$RECORDINGS_DIR/"
        else
            log "Skipping (exists): $BASENAME"
        fi
    done
    
    log "Sync complete"
}

# Transcribe with MacWhisper CLI or whisper.cpp
transcribe_file() {
    local WAV_FILE="$1"
    local BASENAME=$(basename "$WAV_FILE" .wav)
    local TRANSCRIPT_FILE="$TRANSCRIPTS_DIR/${BASENAME}.md"
    
    if [ -f "$TRANSCRIPT_FILE" ]; then
        log "Transcript exists: $BASENAME"
        return 0
    fi
    
    log "Transcribing: $BASENAME"
    
    # Try MacWhisper CLI first
    if command -v macwhisper &> /dev/null; then
        macwhisper transcribe "$WAV_FILE" --output "$TRANSCRIPTS_DIR/${BASENAME}.txt" --model large-v3
        TRANSCRIPT=$(cat "$TRANSCRIPTS_DIR/${BASENAME}.txt")
        rm "$TRANSCRIPTS_DIR/${BASENAME}.txt"
    # Try whisper.cpp
    elif [ -f "$HOME/whisper.cpp/main" ]; then
        TRANSCRIPT=$("$HOME/whisper.cpp/main" -m "$HOME/whisper.cpp/models/ggml-large-v3.bin" -f "$WAV_FILE" -otxt 2>/dev/null)
    # Try Python whisper
    elif command -v whisper &> /dev/null; then
        TRANSCRIPT=$(whisper "$WAV_FILE" --model large-v3 --output_format txt --output_dir /tmp 2>/dev/null && cat "/tmp/${BASENAME}.txt")
    else
        error "No Whisper installation found"
        return 1
    fi
    
    # Create Obsidian markdown note
    RECORDING_DATE=$(echo "$BASENAME" | grep -oE '[0-9]{8}_[0-9]{6}' | sed 's/_/ /' | sed 's/\([0-9]\{4\}\)\([0-9]\{2\}\)\([0-9]\{2\}\)/\1-\2-\3/')
    
    cat > "$TRANSCRIPT_FILE" << EOF
---
type: voice-note
date: $RECORDING_DATE
audio: [[recordings/$BASENAME.wav]]
tags: [voice-note, transcript]
---

# Voice Note - $RECORDING_DATE

## Transcript

$TRANSCRIPT

## Summary

*Pending LLM analysis*

---
*Transcribed automatically*
EOF
    
    log "Created transcript: $TRANSCRIPT_FILE"
}

# Transcribe all new recordings
transcribe_all() {
    log "Transcribing new recordings..."
    
    for WAV_FILE in "$RECORDINGS_DIR"/*.wav; do
        [ -f "$WAV_FILE" ] || continue
        transcribe_file "$WAV_FILE"
    done
    
    log "Transcription complete"
}

# Query with local LLM via vLLM
query_llm() {
    local PROMPT="$1"
    
    if ! curl -s "$VLLM_ENDPOINT/models" &> /dev/null; then
        warn "vLLM server not running at $VLLM_ENDPOINT"
        return 1
    fi
    
    RESPONSE=$(curl -s "$VLLM_ENDPOINT/chat/completions" \
        -H "Content-Type: application/json" \
        -d "{
            \"model\": \"$VLLM_MODEL\",
            \"messages\": [{\"role\": \"user\", \"content\": \"$PROMPT\"}],
            \"temperature\": 0.7,
            \"max_tokens\": 2048
        }" | jq -r '.choices[0].message.content')
    
    echo "$RESPONSE"
}

# Summarize a transcript with LLM
summarize_transcript() {
    local TRANSCRIPT_FILE="$1"
    local BASENAME=$(basename "$TRANSCRIPT_FILE")
    
    log "Summarizing: $BASENAME"
    
    CONTENT=$(cat "$TRANSCRIPT_FILE")
    PROMPT="Please analyze this voice note transcript and provide:
1. A brief summary (2-3 sentences)
2. Key points or action items
3. Any important topics mentioned

Transcript:
$CONTENT"
    
    SUMMARY=$(query_llm "$PROMPT")
    
    if [ -n "$SUMMARY" ]; then
        # Update the markdown file with summary
        sed -i.bak "s/\*Pending LLM analysis\*/$SUMMARY/" "$TRANSCRIPT_FILE"
        rm "${TRANSCRIPT_FILE}.bak"
        log "Summary added to: $BASENAME"
    fi
}

# Main menu
show_help() {
    cat << EOF
Voice Recorder Sync & Transcribe

Usage: $(basename "$0") [command]

Commands:
    sync        Sync recordings from Android device
    transcribe  Transcribe all new recordings
    summarize   Summarize transcripts with LLM
    all         Run sync, transcribe, and summarize
    query       Interactive LLM query mode
    help        Show this help

Environment variables:
    OBSIDIAN_VAULT   Path to Obsidian vault (default: ~/obsidian-vault)
    VLLM_ENDPOINT    vLLM API endpoint (default: http://localhost:8000/v1)
    VLLM_MODEL       Model name (default: Qwen/Qwen2.5-72B-Instruct-AWQ)

EOF
}

# Interactive query mode
interactive_query() {
    log "Interactive LLM Query Mode (type 'exit' to quit)"
    echo ""
    
    while true; do
        echo -n "Query> "
        read -r QUERY
        
        if [ "$QUERY" = "exit" ] || [ "$QUERY" = "quit" ]; then
            break
        fi
        
        if [ -n "$QUERY" ]; then
            echo ""
            query_llm "$QUERY"
            echo ""
        fi
    done
}

# Main
case "${1:-help}" in
    sync)
        find_device
        sync_recordings
        ;;
    transcribe)
        transcribe_all
        ;;
    summarize)
        for TRANSCRIPT in "$TRANSCRIPTS_DIR"/*.md; do
            [ -f "$TRANSCRIPT" ] || continue
            if grep -q "Pending LLM analysis" "$TRANSCRIPT"; then
                summarize_transcript "$TRANSCRIPT"
            fi
        done
        ;;
    all)
        find_device
        sync_recordings
        transcribe_all
        log "Summarizing with LLM..."
        for TRANSCRIPT in "$TRANSCRIPTS_DIR"/*.md; do
            [ -f "$TRANSCRIPT" ] || continue
            if grep -q "Pending LLM analysis" "$TRANSCRIPT"; then
                summarize_transcript "$TRANSCRIPT"
            fi
        done
        log "All done!"
        ;;
    query)
        interactive_query
        ;;
    help|*)
        show_help
        ;;
esac
