"""Device selection for host microphone capture."""

import subprocess
import sys


def uses_pulse(device: str | None) -> bool:
    return device is not None and sys.platform.startswith("linux")


def select_microphone(devices, requested: str):
    """Match an input by ID, exact name, or a unique case-insensitive substring."""
    query = requested.casefold()
    exact = [device for device in devices if query in (str(device[0]).casefold(), device[1].casefold())]
    matches = exact or [device for device in devices if query in device[1].casefold()]
    if len(matches) == 1:
        return matches[0][0]
    listing = "\n".join(f"  {key}: {name}" if key != name else f"  {name}" for key, name in devices)
    problem = "is ambiguous" if matches else "was not found"
    raise ValueError(f"Input device {requested!r} {problem}. Available inputs:\n{listing or '  (none)'}")


def pulse_source(requested: str) -> str:
    """Resolve a PulseAudio or PipeWire source, excluding playback monitors."""
    try:
        sources = subprocess.check_output(
            ["pactl", "list", "short", "sources"], text=True, encoding="utf-8",
        )
    except (OSError, subprocess.CalledProcessError) as exc:
        raise ValueError("Could not list audio inputs using pactl.") from exc
    entries = [line.split("\t") for line in sources.splitlines()]
    devices = [(entry[0], entry[1]) for entry in entries if len(entry) > 1 and not entry[1].endswith(".monitor")]
    source_id = select_microphone(devices, requested)
    return dict(devices)[source_id]
