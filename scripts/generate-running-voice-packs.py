#!/usr/bin/env python3
"""Build DUNE's Korean running voice resources from the Supertonic 3 presets.

Run with the Supertonic Python SDK (including numpy and soundfile) installed
and a downloaded Supertonic 3 model directory. macOS afconvert encodes
individual clips as AAC; the index records their byte ranges in each pack.
"""

import argparse
import json
import pathlib
import shutil
import subprocess
import tempfile
from importlib.metadata import version

import numpy as np
from supertonic import TTS


VOICES = ("M1", "M5", "F1", "F5")
SINO = ("", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구")
NATIVE_HOURS = (
    "한", "두", "세", "네", "다섯", "여섯", "일곱", "여덟", "아홉", "열",
    "열한", "열두", "열세", "열네", "열다섯", "열여섯", "열일곱", "열여덟",
    "열아홉", "스무", "스물한", "스물두", "스물세", "스물네",
)


def sino_number(number: int) -> str:
    tens, ones = divmod(number, 10)
    prefix = (SINO[tens] if tens > 1 else "") + "십" if tens else ""
    return prefix + SINO[ones]


def phrases() -> dict[str, str]:
    result = {
        "started": "러닝을 시작합니다.",
        "paused": "러닝을 일시 정지합니다.",
        "resumed": "러닝을 다시 시작합니다.",
        "ended": "러닝을 종료합니다.",
        "too-fast": "목표 페이스보다 빠릅니다. 속도를 늦춰 주세요.",
        "too-slow": "목표 페이스보다 느립니다. 속도를 높여 주세요.",
        "distance-500": "오백 미터,",
        "distance-1000": "일 킬로미터,",
        "distance-2000": "이 킬로미터,",
        "pace": "킬로미터당 페이스,",
    }
    result.update({f"hour-{i}": f"{hour} 시간" for i, hour in enumerate(NATIVE_HOURS, 1)})
    for i in range(1, 60):
        result[f"minute-{i}"] = f"{sino_number(i)} 분"
        result[f"second-{i}"] = f"{sino_number(i)} 초"
    return result


def trimmed_waveform(waveform: np.ndarray, rate: int) -> np.ndarray:
    """Trim model padding while retaining audible low-amplitude consonants."""
    samples = np.asarray(waveform).reshape(-1)
    if not samples.size or not np.isfinite(samples).all():
        raise ValueError("Invalid synthesized waveform")
    peak = float(np.max(np.abs(samples)))
    audible = np.flatnonzero(np.abs(samples) > max(0.0008, peak * 0.004))
    if not audible.size:
        raise ValueError("Silent synthesized waveform")
    padding = int(rate * 0.045)
    return samples[max(0, audible[0] - padding):min(samples.size, audible[-1] + padding + 1)]


def generate_voice(tts: TTS, voice: str, directory: pathlib.Path, seed: int) -> int:
    style = tts.get_voice_style(voice_name=voice)
    index = {}
    offset = 0
    with tempfile.TemporaryDirectory(prefix="dune-voice-clip-") as temp:
        wav_path = pathlib.Path(temp) / "clip.wav"
        m4a_path = pathlib.Path(temp) / "clip.m4a"
        with (directory / f"{voice}.bin").open("wb") as pack:
            for position, (clip_id, text) in enumerate(phrases().items()):
                np.random.seed(seed + position)
                wav, _ = tts.synthesize(
                    text=text, voice_style=style, lang="ko", speed=1.05
                )
                tts.save_audio(trimmed_waveform(wav, tts.sample_rate), str(wav_path))
                m4a_path.unlink(missing_ok=True)
                subprocess.run(
                    ["afconvert", "-f", "m4af", "-d", "aac ", "-b", "48000",
                     "-q", "127", str(wav_path), str(m4a_path)],
                    check=True,
                )
                data = m4a_path.read_bytes()
                if len(data) < 100 or data[4:8] != b"ftyp":
                    raise ValueError(f"Invalid M4A audio: {voice}/{clip_id}")
                index[clip_id] = {"offset": offset, "length": len(data)}
                pack.write(data)
                offset += len(data)
                if (position + 1) % 30 == 0:
                    print(f"{voice}: {position + 1}/{len(phrases())}", flush=True)
    (directory / f"{voice}.json").write_text(
        json.dumps(index, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    )
    return offset


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model-dir", type=pathlib.Path, required=True)
    parser.add_argument("--output-dir", type=pathlib.Path, required=True)
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    tts = TTS(model="supertonic-3", model_dir=args.model_dir, auto_download=False)
    print(f"Supertonic SDK {version('supertonic')}, {tts.sample_rate} Hz", flush=True)
    with tempfile.TemporaryDirectory(prefix="dune-running-voice-packs-") as temp:
        directory = pathlib.Path(temp)
        for voice_index, voice in enumerate(VOICES):
            bytes_written = generate_voice(tts, voice, directory, 4200 + voice_index * 1000)
            print(f"Completed {voice}: {len(phrases())} clips, {bytes_written:,} bytes", flush=True)
        for file in directory.iterdir():
            shutil.copy2(file, args.output_dir / file.name)


if __name__ == "__main__":
    main()
