#!/usr/bin/env python3
"""Exercise the r2c assembler with synthetic payloads and temporary outputs."""

import hashlib
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
BUILDER = ROOT / "build" / "make-bundle.py"


class MakeBundleTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        base = Path(temp.name)
        self.repo = base / "repo"
        for source in ("docs", "dts", "linux", "macos", "patches/linux", "build"):
            shutil.copytree(ROOT / source, self.repo / source)
        self.outputs = base / "outputs"
        self.outputs.mkdir()
        self.out = self.outputs / "r2c"
        self.payload = base / "payload"
        self.payload.mkdir()
        self.payload_file = self.payload / "synthetic.bin"
        self.payload_file.write_bytes(b"synthetic r2c payload\n")
        self.digest = hashlib.sha256(self.payload_file.read_bytes()).hexdigest()
        manifests = self.repo / "manifests"
        manifests.mkdir()
        (manifests / "payload-r1.json").write_text(
            json.dumps({"payload": {self.payload_file.name: self.digest}, "sources": {}})
        )
        self.release_manifest = manifests / "r2c.json"
        self.prior_manifest = b'{"prior": true}\n'
        self.release_manifest.write_bytes(self.prior_manifest)

    def build(self):
        return subprocess.run(
            [sys.executable, str(BUILDER), str(self.repo), str(self.payload), str(self.out)],
            capture_output=True,
            text=True,
        )

    def assert_build_succeeds(self):
        result = self.build()
        self.assertEqual(result.returncode, 0, result.stderr)

    def assert_failed_attempt_left_no_output(self):
        self.assertEqual(list(self.outputs.iterdir()), [])
        self.assertEqual(self.release_manifest.read_bytes(), self.prior_manifest)

    def test_bundle_keeps_historical_sources_and_checksums(self):
        self.assertTrue((self.repo / "patches/linux/config").is_dir())
        self.assert_build_succeeds()
        self.assertEqual(
            {item.name for item in self.out.iterdir()},
            {"k114s-repair", "tools", "linux", "src", "payload", "manifest.json", "README.md", "SHA256SUMS"},
        )
        historical = (ROOT / "releases/r1/SHA256SUMS").read_text().splitlines()
        expected_src = {line.split("./src/", 1)[1] for line in historical if "  ./src/" in line}
        self.assertEqual({item.name for item in (self.out / "src").iterdir()}, expected_src)

        sums = {}
        for line in (self.out / "SHA256SUMS").read_text().splitlines():
            checksum, name = line.split("  ./", 1)
            self.assertNotIn(name, sums)
            sums[name] = checksum
        actual = {
            path.relative_to(self.out).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in self.out.rglob("*")
            if path.is_file() and path != self.out / "SHA256SUMS"
        }
        self.assertEqual(sums, actual)
        self.assertEqual(actual["payload/synthetic.bin"], self.digest)
        self.assertEqual(self.release_manifest.read_bytes(), (self.out / "manifest.json").read_bytes())

    def test_existing_output_is_preserved(self):
        self.out.mkdir()
        sentinel = self.out / "keep"
        sentinel.write_bytes(b"previous bundle")
        result = self.build()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("already exists", result.stderr)
        self.assertEqual(list(self.out.iterdir()), [sentinel])
        self.assertEqual(sentinel.read_bytes(), b"previous bundle")
        self.assertEqual(self.release_manifest.read_bytes(), self.prior_manifest)

    def test_invalid_payload_leaves_no_output(self):
        self.payload_file.write_bytes(b"unexpected payload")
        result = self.build()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("does not match manifests/payload-r1.json", result.stderr)
        self.assert_failed_attempt_left_no_output()

    def test_interrupted_copy_keeps_output_hidden_and_allows_retry(self):
        main = runpy.run_path(str(BUILDER))["main"]

        def interrupt_copy(source, destination):
            self.assertEqual(Path(source), self.payload_file)
            Path(destination).write_bytes(b"partial payload")
            self.assertFalse(self.out.exists())
            raise KeyboardInterrupt

        with patch("shutil.copyfile", side_effect=interrupt_copy):
            with self.assertRaises(KeyboardInterrupt):
                main(str(self.repo), str(self.payload), str(self.out))
        self.assert_failed_attempt_left_no_output()
        self.assert_build_succeeds()

    def test_manifest_replace_failure_preserves_prior_manifest_and_allows_retry(self):
        main = runpy.run_path(str(BUILDER))["main"]
        with patch("os.replace", side_effect=OSError("injected manifest replace failure")):
            with self.assertRaisesRegex(OSError, "injected manifest replace failure"):
                main(str(self.repo), str(self.payload), str(self.out))
        self.assert_failed_attempt_left_no_output()
        self.assert_build_succeeds()


if __name__ == "__main__":
    unittest.main()
