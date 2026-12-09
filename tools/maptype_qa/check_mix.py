"""Match each private voice and the upgrade sound against a recorded EXE or Android master mix."""
import argparse
import json
from pathlib import Path
import subprocess

import numpy as np


def samples(path):
    audio = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path), "-vn", "-ac", "1",
                                     "-af", "highpass=f=240", "-ar", "8000", "-f", "f32le", "-"])
    return np.frombuffer(audio, dtype="<f4").astype(np.float64)


def check_mix(recording, source, manifest_path=None):
    mix = samples(recording)
    manifest_path = manifest_path or source.parents[1] / "Audio/OperatorVoices.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    clips = sorted({source / entry["file"] for role in manifest.values()
                    for entries in role["clips"].values() for entry in entries})
    if not clips or np.std(mix) <= 0.002:
        raise ValueError("Empty reference manifest or silent recording")
    energy = np.r_[0.0, np.cumsum(mix * mix)]
    failures = []
    for path in clips + [source / "g_ui_charupgrade.mp3"]:
        ref = samples(path)
        length = len(ref)
        if length > len(mix):
            raise ValueError("Recording too short")
        n = 1 << (len(mix) + length - 1).bit_length()
        convolution = np.fft.irfft(np.fft.rfft(mix, n) * np.fft.rfft(ref[::-1], n), n)
        norm = np.sqrt(np.maximum(1e-10, energy[length:] - energy[:-length])) * np.linalg.norm(ref)
        scores = convolution[length - 1:len(mix)] / norm
        best = np.argmax(scores)
        print(f"{path.name} t={best / 8000:.3f}s clip={length / 8000:.3f}s correlation={scores[best]:.3f}")
        if scores[best] < 0.25:
            failures.append(path.name)
    if failures:
        raise ValueError(f"Clips missing from recorded mix: {failures}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("recording", type=Path)
    parser.add_argument("private_source", type=Path)
    parser.add_argument("--manifest", type=Path)
    args = parser.parse_args()
    check_mix(args.recording, args.private_source, args.manifest)
