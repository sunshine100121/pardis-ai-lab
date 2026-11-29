"""R18: no fake Android Pocket readiness, no downloads or owner-data changes."""
import json
import tempfile
import unittest
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tool"))
from pala_r18_pocket_preflight import REQUIRED, assess


def check(folder, runtime=None, *, abi="arm64-v8a", license=False,
          pipeline=False, device=False, gyro=True):
    return assess(folder, runtime, abi=abi,
                  noncommercial_terms_accepted=license,
                  pipeline_proven=pipeline,
                  device_audio_proven=device,
                  gyro_preserved=gyro)


class PocketPreflightTest(unittest.TestCase):
    def test_empty_model_is_blocked_and_reports_actual_absence(self):
        with tempfile.TemporaryDirectory() as td:
            result = check(Path(td))
            self.assertEqual(result["status"], "BLOCKED")
            self.assertEqual(result["model_files_present"], 0)
            self.assertIn("ANDROID_LIBONNXRUNTIME_SO_NOT_PROVEN", result["blockers"])
            self.assertIn("PERSIAN_G2P_AND_MULTIGRAPH_PIPELINE_NOT_PROVEN",
                          result["blockers"])
            self.assertIn("ACTUAL_TABLET_PCM_RTF_RAM_NOT_PROVEN",
                          result["blockers"])

    def test_missing_graph_or_empty_graph_does_not_count(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            for name in REQUIRED:
                (root / name).write_bytes(b'{}' if name == 'manifest.json'
                                          else b'x')
            (root / "g2p_decoder.onnx").write_bytes(b'')
            result = check(root)
            self.assertIn("g2p_decoder.onnx", result["missing_files"])
            self.assertFalse(result["manifest_parseable"])  # empty {} is invalid

    def test_fake_runtime_and_wrong_abi_are_rejected(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            library = root / "fake.so"
            library.write_bytes(b"x")
            result = check(root, library, abi="x86_64")
            self.assertIn("ANDROID_ARM64_ABI_NOT_CONFIRMED", result["blockers"])
            self.assertFalse(result["android_ort_library_present"])

    def test_full_fixture_only_qualifies_as_prototype_not_proven_playback(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            for name in REQUIRED:
                (root / name).write_bytes(
                    json.dumps({"revision": "fixture"}).encode()
                    if name == "manifest.json" else b'not-a-real-onnx')
            library = root / "libonnxruntime.so"
            library.write_bytes(b'fake-so')
            blocked = check(root, library, license=True, pipeline=False,
                            device=False, gyro=True)
            self.assertEqual(blocked["status"], "BLOCKED")
            self.assertIn("PERSIAN_G2P_AND_MULTIGRAPH_PIPELINE_NOT_PROVEN",
                          blocked["blockers"])
            # These booleans can only be supplied from independent evidence
            # on a real device. A filename-only fixture is never playback PASS.
            eligible = check(root, library, license=True, pipeline=True,
                             device=True, gyro=True)
            self.assertEqual(eligible["status"], "ELIGIBLE_FOR_OPTIONAL_PROTOTYPE")
            self.assertIn("instrumented native Android run", eligible["note"])

    def test_preserving_gyro_is_mandatory(self):
        with tempfile.TemporaryDirectory() as td:
            result = check(Path(td), gyro=False)
            self.assertIn("GYRO_SAFE_FALLBACK_NOT_CONFIRMED", result["blockers"])


if __name__ == "__main__":
    unittest.main()
