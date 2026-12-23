#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""build/validate-config.py, and the list of kernel options this Mac needs (patches/linux/config/k114s.config)."""
import contextlib
import gzip
import importlib.util
import io
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
K114S = ROOT / 'patches' / 'linux' / 'config' / 'k114s.config'
COUNT = 391  # options in that list; adding or dropping one is a decision, so change this number with it

spec = importlib.util.spec_from_file_location('validate_config', ROOT / 'build' / 'validate-config.py')
vc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vc)


class ConfigTestCase(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.tmp = Path(self.dir.name)

    def write(self, name, text):
        path = self.tmp / name
        path.write_text(text)
        return path

    def run_with(self, *argv):
        """Exit status and everything printed."""
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = vc.main([str(a) for a in argv])
        return code, out.getvalue()


class Checker(ConfigTestCase):
    def test_pass_and_module_or_built_in(self):
        config = self.write('.config', 'CONFIG_A=y\nCONFIG_B=y\nCONFIG_C=m\n# CONFIG_D is not set\n'
                                       'CONFIG_S="-ARCH"\nCONFIG_N=5\n')
        wanted = self.write('f.config', '# why\nCONFIG_A=y\nCONFIG_B=m\nCONFIG_C=m\n# CONFIG_D is not set\n'
                                        '# CONFIG_E is not set\nCONFIG_S="-ARCH"\nCONFIG_N=5\n')
        self.assertEqual(self.run_with(config, wanted), (0, 'validate-config: passed: 7 requirements, 0 not met\n'))

    def test_dropped_wrong_and_forbidden(self):
        config = self.write('.config', 'CONFIG_A=m\nCONFIG_F=y\nCONFIG_S="-x"\n# CONFIG_G is not set\n')
        wanted = self.write('f.config', 'CONFIG_A=y\nCONFIG_MISSING=m\n# CONFIG_F is not set\n'
                                        'CONFIG_S="-ARCH"\nCONFIG_G=m\n')
        code, out = self.run_with(config, wanted)
        self.assertEqual(code, 1)
        for text in ('CONFIG_A: wanted y, got m', 'CONFIG_MISSING: wanted m, got absent',
                     'CONFIG_F: wanted n, got y', 'CONFIG_S: wanted "-ARCH", got "-x"',
                     'CONFIG_G: wanted m, got n', '5 requirements, 5 not met'):
            self.assertIn(text, out)

    def test_compressed_config(self):
        packed = self.tmp / 'config.gz'
        packed.write_bytes(gzip.compress(b'CONFIG_A=y\n'))
        wanted = self.write('f.config', 'CONFIG_A=y\nCONFIG_B=m\n')
        code, out = self.run_with(packed, wanted)
        self.assertEqual(code, 1)
        self.assertIn('2 requirements, 1 not met', out)
        packed.write_bytes(packed.read_bytes()[:-9])
        self.assertEqual(self.run_with(packed, wanted)[0], 2)

    def test_config_inside_the_image(self):
        config = self.write('config', '# CONFIG_APPLE_SOC_SLEEP is not set\n')
        image = self.tmp / 'Image'
        packed = gzip.compress(config.read_bytes())
        cases = (
            ('matching', b'IKCFG_ST' + packed + b'IKCFG_ED', 0, ''),
            ('different', b'IKCFG_ST' + gzip.compress(b'CONFIG_APPLE_SOC_SLEEP=y\n') + b'IKCFG_ED',
             1, 'embedded configuration differs'),
            ('missing', b'plain kernel data', 2, 'no embedded kernel configuration'),
            ('incomplete', b'IKCFG_ST' + packed[:-4] + b'IKCFG_ED', 2, 'embedded kernel configuration'),
        )
        for case, payload, expected, message in cases:
            with self.subTest(case=case):
                image.write_bytes(b'kernel prefix' + payload + b'kernel suffix')
                code, out = self.run_with('--image', image, config, config)
                self.assertEqual(code, expected, out)
                self.assertIn(message, out)

    def test_unusable_input(self):
        config = self.write('.config', 'CONFIG_A=y\n')
        one = self.write('one.config', 'CONFIG_A=y\n')
        for message, arguments in (
                ('fragments disagree', (config, one, self.write('two.config', 'CONFIG_A=m\n'))),
                ('requested as m, earlier as y', (config, self.write('d.config', 'CONFIG_A=y\nCONFIG_A=m\n'))),
                ('comment after the value', (config, self.write('t.config', 'CONFIG_A=y # because\n'))),
                ('not a configuration line', (config, self.write('j.config', 'CONFIG_A=y\nselect FOO\n'))),
                ('No such file', (self.tmp / 'absent', one)),
                ('no CONFIG_ lines', (self.write('empty', '# nothing\n'), one))):
            with self.subTest(message=message):
                code, out = self.run_with(*arguments)
                self.assertEqual(code, 2)
                self.assertIn(message, out)


class K114sOptions(ConfigTestCase):
    """The list itself, used when no other is named. A later line of a .config wins, so each case adds one."""

    def check(self, extra=''):
        return self.run_with(self.write('.config', K114S.read_text() + extra))

    def test_complete_configuration_passes(self):
        self.assertEqual(self.check(), (0, f'validate-config: passed: {COUNT} requirements, 0 not met\n'))

    def test_dangerous_settings_are_refused(self):
        for line, why in (
                ('CONFIG_LOCALVERSION=""', 'the desktop and the packages look for the -ARCH ending'),
                ('CONFIG_MODVERSIONS=y', 'the modules and the kernel are always replaced together'),
                ('CONFIG_CAPTURE_PRIVACY_DEFAULT_MODE=0', "Kconfig's default: camera without indicator"),
                ('# CONFIG_CAPTURE_PRIVACY is not set', 'the same'),
                ('CONFIG_APPLE_SOC_SLEEP=y', "on in upstream's shared configuration"),
                ('CONFIG_DRM_AURORA=m', "on in upstream's shared configuration"),
                ('CONFIG_CIFS_ALLOW_INSECURE_LEGACY=y', 'on by default'),
                ('CONFIG_DRM_APPLE=y', 'the display driver would start before the disk is unlocked'),
                ('CONFIG_DRM_APPLE_FABRIC_CORE=y', 'the same'),
                ('# CONFIG_DRM_APPLE_FABRIC_CORE is not set', 'the display driver needs it'),
                ('# CONFIG_NTSYNC is not set', 'loaded at every boot')):
            with self.subTest(line=line, why=why):
                code, out = self.check(line + '\n')
                self.assertEqual(code, 1)
                self.assertIn(f'FAIL {line.removeprefix("# ").partition("=")[0].partition(" ")[0]}:', out)
                self.assertIn(' 1 not met', out)


if __name__ == '__main__':
    unittest.main()
