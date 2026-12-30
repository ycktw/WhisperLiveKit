.PHONY: help run cmd local

ASR_LANG := $(if $(filter command line,$(origin LANG)),$(LANG),auto)
MODEL ?= small
ARGS ?=
OUTPUT ?=
DEVICE ?= webcam
export WLK_MAKE_OUTPUT := $(OUTPUT)
export WLK_MAKE_DEVICE := $(DEVICE)
MIC_FLAGS := -MicrophoneOnly --MicrophoneOnly
ASR_ARGS = --model "$(MODEL)" --backend faster-whisper --backend-policy localagreement $(if $(filter-out auto,$(ASR_LANG)),--language "$(ASR_LANG)")
SERVER_ARGS = $(ASR_ARGS) --port 18765 --log-level INFO $(filter-out $(MIC_FLAGS),$(ARGS))
LOCAL_ARGS = listen $(ASR_ARGS) $(ARGS)
ENTRY_POINT = $(if $(filter local,$@),wlk,whisperlivekit-server)
RUN_ARGS = $(if $(filter local,$@),$(LOCAL_ARGS),$(SERVER_ARGS))
SHOW_SYSTEM_AUDIO = $(if $(filter local,$@),,$(if $(filter $(MIC_FLAGS),$(ARGS)),,yes))
SYSTEM_AUDIO_HINT := Mic + system audio (Chrome or Edge): http://localhost:18765/?systemAudio=1

help:
	@echo "make run [LANG=auto|zh|en] [MODEL=small] [OUTPUT=output.log] [ARGS='...']"
	@echo "make cmd [LANG=auto|zh|en] [OUTPUT=output.log] [ARGS='...']  (tiny.en)"
	@echo "make local [DEVICE=webcam] [LANG=auto|zh|en] [MODEL=small] [OUTPUT=output.log]"
	@echo "Use ARGS=-MicrophoneOnly to hide the system audio URL."

cmd: override MODEL := tiny.en

ifneq ($(ASR_LANG),$(filter auto zh en,$(ASR_LANG)))
$(error LANG must be auto, zh or en)
endif
ifneq ($(words $(ASR_LANG)),1)
$(error LANG must be auto, zh or en)
endif

ifeq ($(OS),Windows_NT)
SHELL := cmd.exe
.SHELLFLAGS := /c

WINDOWS_COMMAND = $$ErrorActionPreference = 'Stop'; \
		$$venv = @($$env:VIRTUAL_ENV, '.venv', '../.venv', '../.venv312') | Where-Object { $$_ -and (Test-Path (Join-Path $$_ 'Scripts/python.exe')) } | Select-Object -First 1; \
		if (!$$venv) { py -3.12 -m venv .venv; if ($$LASTEXITCODE) { exit $$LASTEXITCODE }; $$venv = '.venv' }; \
		$$python = Join-Path $$venv 'Scripts/python.exe'; $$server = Join-Path $$venv 'Scripts/$(ENTRY_POINT).exe'; \
		if (!(Test-Path $$server)) { & $$python -m pip install -e .; if ($$LASTEXITCODE) { exit $$LASTEXITCODE } }; \
		Remove-Item Env:CUDA_VISIBLE_DEVICES -ErrorAction SilentlyContinue; \
		$$nvidia = Join-Path $$venv 'Lib/site-packages/nvidia'; \
		$$env:Path = (Join-Path $$nvidia 'cublas/bin') + ';' + (Join-Path $$nvidia 'cuda_nvrtc/bin') + ';' + $$env:Path; \
		$(if $(filter local,$@),& $$python -c 'import sounddevice'; if ($$LASTEXITCODE) { & $$python -m pip install -e '.[listen]'; if ($$LASTEXITCODE) { exit $$LASTEXITCODE } };) \
		$$options = @(); \
		if ($$env:WLK_MAKE_OUTPUT) { $$options += @('--transcript-output', $$env:WLK_MAKE_OUTPUT) }; \
		$(if $(filter local,$@),$$options += @('--device', $$env:WLK_MAKE_DEVICE);) \
		$(if $(SHOW_SYSTEM_AUDIO),Write-Host '$(SYSTEM_AUDIO_HINT)';) \
		& $$server $(subst ",',$(RUN_ARGS)) @options; exit $$LASTEXITCODE

run cmd local:
	@powershell.exe -NoProfile -Command "$(WINDOWS_COMMAND)"
else
run cmd local:
	@set -e; \
	venv=; \
	for candidate in "$$VIRTUAL_ENV" .venv ../.venv ../.venv312; do \
		if [ -n "$$candidate" ] && "$$candidate/bin/python" -c 'import sys; sys.exit(not (3,11) <= sys.version_info < (3,14))' 2>/dev/null; then \
			venv="$$candidate"; break; \
		fi; \
	done; \
	if [ -z "$$venv" ]; then venv=.venv; python3.12 -m venv "$$venv"; fi; \
	. "$$venv/bin/activate"; \
	if [ ! -x "$$VIRTUAL_ENV/bin/$(ENTRY_POINT)" ]; then \
		"$$VIRTUAL_ENV/bin/python" -m pip install -e .; \
	fi; \
	$(if $(filter local,$@),if [ "$$(uname -s)" != Linux ] && ! "$$VIRTUAL_ENV/bin/python" -c 'import sounddevice' 2>/dev/null; then "$$VIRTUAL_ENV/bin/python" -m pip install -e '.[listen]'; fi;) \
	unset CUDA_VISIBLE_DEVICES; \
	for dir in "$$VIRTUAL_ENV"/lib/python*/site-packages/nvidia; do \
		if [ -d "$$dir" ]; then \
			export LD_LIBRARY_PATH="$$dir/cublas/lib:$$dir/cudnn/lib:$$dir/cuda_nvrtc/lib$${LD_LIBRARY_PATH:+:$$LD_LIBRARY_PATH}"; \
		fi; \
	done; \
	set --; \
	if [ -n "$$WLK_MAKE_OUTPUT" ]; then set -- --transcript-output "$$WLK_MAKE_OUTPUT"; fi; \
	$(if $(filter local,$@),set -- "$$@" --device "$$WLK_MAKE_DEVICE";) \
	$(if $(SHOW_SYSTEM_AUDIO),echo '$(SYSTEM_AUDIO_HINT)';) \
	exec "$$VIRTUAL_ENV/bin/$(ENTRY_POINT)" $(RUN_ARGS) "$$@"
endif
