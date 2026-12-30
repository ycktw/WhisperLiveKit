.PHONY: help run cmd

ASR_LANG := $(if $(filter command line,$(origin LANG)),$(LANG),auto)
MODEL ?= small
ARGS ?=
MIC_FLAGS := -MicrophoneOnly --MicrophoneOnly
SERVER_ARGS = --model "$(MODEL)" --backend faster-whisper --backend-policy localagreement --port 18765 --log-level INFO $(if $(filter-out auto,$(ASR_LANG)),--language "$(ASR_LANG)") $(filter-out $(MIC_FLAGS),$(ARGS))
SYSTEM_AUDIO_HINT := Mic + system audio (Chrome or Edge): http://localhost:18765/?systemAudio=1

help:
	@echo "make run [LANG=auto|zh|en] [MODEL=small] [ARGS='...']"
	@echo "make cmd [LANG=auto|zh|en] [ARGS='...']  (tiny.en)"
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
		$$python = Join-Path $$venv 'Scripts/python.exe'; $$server = Join-Path $$venv 'Scripts/whisperlivekit-server.exe'; \
		if (!(Test-Path $$server)) { & $$python -m pip install -e .; if ($$LASTEXITCODE) { exit $$LASTEXITCODE } }; \
		Remove-Item Env:CUDA_VISIBLE_DEVICES -ErrorAction SilentlyContinue; \
		$$nvidia = Join-Path $$venv 'Lib/site-packages/nvidia'; \
		$$env:Path = (Join-Path $$nvidia 'cublas/bin') + ';' + (Join-Path $$nvidia 'cuda_nvrtc/bin') + ';' + $$env:Path; \
		$(if $(filter $(MIC_FLAGS),$(ARGS)),,Write-Host '$(SYSTEM_AUDIO_HINT)';) \
		& $$server $(subst ",',$(SERVER_ARGS)); exit $$LASTEXITCODE

run cmd:
	@powershell.exe -NoProfile -Command "$(WINDOWS_COMMAND)"
else
run cmd:
	@set -e; \
	venv=; \
	for candidate in "$$VIRTUAL_ENV" .venv ../.venv ../.venv312; do \
		if [ -n "$$candidate" ] && "$$candidate/bin/python" -c 'import sys; sys.exit(not (3,11) <= sys.version_info < (3,14))' 2>/dev/null; then \
			venv="$$candidate"; break; \
		fi; \
	done; \
	if [ -z "$$venv" ]; then venv=.venv; python3.12 -m venv "$$venv"; fi; \
	. "$$venv/bin/activate"; \
	if [ ! -x "$$VIRTUAL_ENV/bin/whisperlivekit-server" ]; then \
		"$$VIRTUAL_ENV/bin/python" -m pip install -e .; \
	fi; \
	unset CUDA_VISIBLE_DEVICES; \
	for dir in "$$VIRTUAL_ENV"/lib/python*/site-packages/nvidia; do \
		if [ -d "$$dir" ]; then \
			export LD_LIBRARY_PATH="$$dir/cublas/lib:$$dir/cudnn/lib:$$dir/cuda_nvrtc/lib$${LD_LIBRARY_PATH:+:$$LD_LIBRARY_PATH}"; \
		fi; \
	done; \
	$(if $(filter $(MIC_FLAGS),$(ARGS)),,echo '$(SYSTEM_AUDIO_HINT)';) \
	exec "$$VIRTUAL_ENV/bin/whisperlivekit-server" $(SERVER_ARGS)
endif
