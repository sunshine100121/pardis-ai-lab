#!/usr/bin/env python3
"""R18 PSH Pocket Farsi v2 ONNX Android feasibility preflight (read-only).

This DOES NOT implement Pocket synthesis, package a model, load a voice,
download any assets, change Android TTS preferences, or assert playback.
Never put a private reference voice in logs / Git.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path

REQUIRED = (
    "flow_lm_step.onnx",
    "mimi_encoder.onnx",
    "mimi_decoder_step_kv.onnx",
    "g2p_encoder.onnx",
    "g2p_decoder.onnx",
    "weights.npz",
    "decode_state_init.npz",
    "manifest.json",
)
# Some ONNX exports use externally stored tensors; inspect manifest and
# graph metadata in the full native prototype, not filename presence alone.
SUPPORTED_ABI = "arm64-v8a"


def assess(model_dir: Path, runtime_so: Path | None, *,
           abi: str, noncommercial_terms_accepted: bool,
           pipeline_proven: bool, device_audio_proven: bool,
           gyro_preserved: bool) -> dict:
    missing = [name for name in REQUIRED
               if not (model_dir / name).is_file()
               or (model_dir / name).stat().st_size == 0]
    manifest_ok = False
    manifest_error = None
    if "manifest.json" not in missing:
        try:
            manifest = json.loads((model_dir / "manifest.json").read_text(
                encoding="utf-8"))
            manifest_ok = isinstance(manifest, dict) and len(manifest) > 0
            if not manifest_ok:
                manifest_error = "manifest_invalid"
        except (OSError, UnicodeError, ValueError):
            manifest_error = "manifest_unreadable"
    runtime_ok = bool(runtime_so and runtime_so.is_file()
                      and runtime_so.stat().st_size > 0
                      and runtime_so.name == "libonnxruntime.so")
    blockers = []
    if abi != SUPPORTED_ABI:
        blockers.append("ANDROID_ARM64_ABI_NOT_CONFIRMED")
    if missing:
        blockers.append("MISSING_MODEL_ASSETS")
    if not manifest_ok:
        blockers.append(manifest_error or "MISSING_OR_INVALID_MANIFEST")
    if not runtime_ok:
        blockers.append("ANDROID_LIBONNXRUNTIME_SO_NOT_PROVEN")
    if not noncommercial_terms_accepted:
        blockers.append("NONCOMMERCIAL_LICENSE_NOT_ACKNOWLEDGED")
    if not pipeline_proven:
        blockers.append("PERSIAN_G2P_AND_MULTIGRAPH_PIPELINE_NOT_PROVEN")
    if not device_audio_proven:
        blockers.append("ACTUAL_TABLET_PCM_RTF_RAM_NOT_PROVEN")
    if not gyro_preserved:
        blockers.append("GYRO_SAFE_FALLBACK_NOT_CONFIRMED")
    return {
        "status": "ELIGIBLE_FOR_OPTIONAL_PROTOTYPE" if not blockers else "BLOCKED",
        "android_abi": abi,
        "model_files_present": len(REQUIRED) - len(missing),
        "required_model_files": len(REQUIRED),
        "missing_files": missing,
        "manifest_parseable": manifest_ok,
        "android_ort_library_present": runtime_ok,
        "blockers": blockers,
        "note": ("File presence alone never verifies model identity, graph "
                 "compatibility, voice quality, memory or offline playback. "
                 "Only an instrumented native Android run can certify them."),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model-dir", type=Path, required=True)
    parser.add_argument("--runtime-so", type=Path)
    parser.add_argument("--abi", default=SUPPORTED_ABI)
    parser.add_argument("--accepted-noncommercial-terms", action="store_true")
    parser.add_argument("--persian-native-pipeline-proven", action="store_true")
    parser.add_argument("--tablet-audio-benchmark-proven", action="store_true")
    parser.add_argument("--gyro-preserved", action="store_true")
    args = parser.parse_args()
    result = assess(args.model_dir, args.runtime_so, abi=args.abi,
        noncommercial_terms_accepted=args.accepted_noncommercial_terms,
        pipeline_proven=args.persian_native_pipeline_proven,
        device_audio_proven=args.tablet_audio_benchmark_proven,
        gyro_preserved=args.gyro_preserved)
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0 if result["status"] == "ELIGIBLE_FOR_OPTIONAL_PROTOTYPE" else 2


if __name__ == "__main__":
    raise SystemExit(main())
