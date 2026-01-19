BRAINDUMP := $(HOME)/braindump
RECORDINGS := $(BRAINDUMP)/recordings
TRANSCRIPTS := $(BRAINDUMP)/transcripts
WHISPER_MODEL := $(HOME)/whisper.cpp/models/ggml-large-v3.bin
ANDROID_DIR := /storage/emulated/0/Android/data/com.obsidian.voicerecorder/files/recordings

.PHONY: sync transcribe all

all: sync transcribe

sync:
	@mkdir -p $(RECORDINGS)
	@if ! command -v adb >/dev/null 2>&1; then \
		echo "Error: adb not found"; exit 1; \
	fi
	@if ! adb devices | grep -q "device$$"; then \
		echo "No Android device connected"; exit 1; \
	fi
	@echo "Syncing from Android..."
	@for f in $$(adb shell "ls $(ANDROID_DIR)/*.wav 2>/dev/null" | tr -d '\r'); do \
		name=$$(basename "$$f"); \
		if [ ! -f "$(RECORDINGS)/$$name" ]; then \
			echo "Pulling: $$name"; \
			adb pull "$$f" $(RECORDINGS)/; \
		fi; \
	done
	@echo "Sync done."

transcribe:
	@mkdir -p $(TRANSCRIPTS)
	@for wav in $(RECORDINGS)/*.wav; do \
		[ -f "$$wav" ] || continue; \
		name=$$(basename "$$wav" .wav); \
		md="$(TRANSCRIPTS)/$$name.md"; \
		if [ ! -f "$$md" ]; then \
			echo "Transcribing: $$name"; \
			text=$$(whisper-cli -m $(WHISPER_MODEL) -f "$$wav" 2>/dev/null | grep -E '^\['); \
			printf '%s\n\n%s\n\n%s\n\n%s\n' "# Transcript" "**Source:** $$name.wav" "---" "$$text" > "$$md"; \
			echo "Created: $$md"; \
		fi; \
	done
	@echo "Transcribe done."
