"""Append confirmed transcript sentences using the audio stream clock."""

import re
from datetime import datetime
from pathlib import Path

from whisperlivekit.timed_objects import ASRToken


_SENTENCE_END = re.compile(r"""(?:[。！？]+|[.!?]+(?=["'”’»）)]*(?:\s|$)))["'”’»）)]*""")


def validate_transcript_path(path):
    if path:
        with Path(path).open("a", encoding="utf-8"):
            pass


class TranscriptLog:
    def __init__(self, path: str):
        self.path = Path(path)
        self.pending = []
        self.start = None

    def add(self, tokens: list[ASRToken], origin: float, separator: str) -> None:
        for token in tokens:
            offset = token.start if token.start is not None else 0.0
            end = 0
            for boundary in _SENTENCE_END.finditer(token.text):
                self._add_part(token.text[end:boundary.end()], offset)
                self.flush(origin, separator)
                end = boundary.end()
            self._add_part(token.text[end:], offset)

    def _add_part(self, text: str, offset: float) -> None:
        if not text.strip():
            return
        if self.start is None:
            self.start = offset
        self.pending.append(text)

    def flush(self, origin: float, separator: str) -> None:
        if self.start is None:
            return
        stamp = datetime.fromtimestamp(origin + self.start).astimezone()
        timestamp = stamp.isoformat(sep=" ", timespec="seconds")
        timestamp = f"{timestamp[:19]} {timestamp[19:]}"
        text = " ".join(separator.join(self.pending).split())
        with self.path.open("a", encoding="utf-8") as output:
            output.write(f"[{timestamp}] {text}\n")
        self.pending.clear()
        self.start = None
