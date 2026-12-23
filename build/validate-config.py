#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Check a finished kernel .config against the list of options this Mac needs.

usage: build/validate-config.py [--image IMAGE] CONFIG [FRAGMENT ...]

CONFIG    a build's .config or /proc/config.gz
FRAGMENT  a list of required options (default: patches/linux/config/k114s.config)
--image   also require that this raw kernel Image carries exactly CONFIG inside

Kconfig drops an option without an error when something it depends on is off, or when the option no longer exists.
This is the check that nothing asked for got lost that way. How a line of the list is judged:

    CONFIG_FOO=y              FOO must be y
    CONFIG_FOO=m              FOO must be m or y; the display driver must be m
    CONFIG_FOO="text" / =123  FOO must have exactly that value
    # CONFIG_FOO is not set   FOO must be off or absent

Exit status: 0 everything holds, 1 something does not, 2 unusable input. Follows the method of validate-config.py in
betizzel/omarchy-m5.
"""
import argparse
import gzip
import re
import sys
import zlib
from pathlib import Path

ASSIGN = re.compile(r'^(CONFIG_[A-Za-z0-9_]+)=(.*)$')
UNSET = re.compile(r'^# (CONFIG_[A-Za-z0-9_]+) is not set$')

K114S = Path(__file__).resolve().parents[1] / 'patches' / 'linux' / 'config' / 'k114s.config'
# These kernels came before the capture privacy and ntsync options.
PRE_R3P_RELEASES = {
    '7.3.0-17.v272-18-k114s-r3g-ARCH',
    '7.3.0-17.v272-18-k114s-r3g-pr3461-ARCH',
    '7.3.0-17.v272-19-k114s-r3h-ARCH',
    '7.3.0-17.v272-20-k114s-r3i-ARCH',
    '7.3.0-17.v272-21-k114s-r3j-ARCH',
    '7.3.0-17.v272-22-k114s-r3k-ARCH',
    '7.3.0-17.v272-23-k114s-r3k-spk-ARCH',
    '7.3.0-17.v272-24-k114s-r3l-spk-ARCH',
    '7.3.0-17.v272-25-k114s-r3m-spk-ARCH',
    '7.3.0-17.v272-26-k114s-r3n-spk-ARCH',
    '7.3.0-17.v272-27-k114s-r3o-spk-ARCH',
}

# Built in, the display driver would start before the disk is unlocked, so 'y' is refused for these two.
MODULE_ONLY = {'CONFIG_DRM_APPLE', 'CONFIG_DRM_APPLE_FABRIC_CORE'}


class InputError(Exception):
    """A file could not be read as a kernel configuration or fragment."""


def read_config(path):
    data = Path(path).read_bytes()
    if data[:2] == b'\x1f\x8b':
        data = gzip.decompress(data)
    return data


def parse(path, fragment=False):
    """Return {CONFIG_NAME: value}; an option that is off has the value 'n'.

    For a fragment, a second, different request for one symbol raises InputError.
    A resolved .config never has duplicates, so the last value simply wins there.
    """
    values = {}
    try:
        text = read_config(path).decode('utf-8', errors='replace')
    except (OSError, EOFError, zlib.error) as error:
        raise InputError(f'{path}: {error}') from error
    for number, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        match = ASSIGN.match(line)
        if match:
            name, value = match.group(1), match.group(2)
        else:
            match = UNSET.match(line)
            if not match:
                if line and not line.startswith('#'):
                    raise InputError(f'{path}:{number}: not a configuration line: {raw!r}')
                continue
            name, value = match.group(1), 'n'
        if fragment:
            if not re.fullmatch(r'[ymn]|-?\d+|0[xX][0-9a-fA-F]+|"[^"]*"', value):
                raise InputError(f'{path}:{number}: {name} has an unusable value {value!r} '
                                 '(a comment after the value is not allowed in a fragment)')
            if name in values and values[name] != value:
                raise InputError(f'{path}:{number}: {name} requested as {value}, '
                                 f'earlier as {values[name]}')
        values[name] = value
    return values


def merge_fragments(paths):
    """The union of the fragments: {name: (value, path)}."""
    wanted = {}
    for path in paths:
        for name, value in parse(path, fragment=True).items():
            if name in wanted and wanted[name][0] != value:
                raise InputError(f'fragments disagree: {name}: {wanted[name][1]} wants {wanted[name][0]}, '
                                 f'{path} wants {value}')
            wanted[name] = (value, path)
    return wanted


def judge(wanted, actual):
    """The requirements that ACTUAL does not meet, as lines of text."""
    failures = []
    for name, (value, source) in wanted.items():
        got = actual.get(name, 'n')
        if got == value or (value == 'm' and got == 'y' and name not in MODULE_ONLY):
            continue
        failures.append(f"{name}: wanted {value}, got {got if name in actual else 'absent'} ({source})")
    return failures


def embedded_config_matches(image, config):
    start = b'IKCFG_ST'
    try:
        data = Path(image).read_bytes()
        expected = read_config(config)
    except (OSError, EOFError, zlib.error) as error:
        raise InputError(str(error)) from error

    offset = data.find(start + b'\x1f\x8b\x08')
    if offset == -1:
        raise InputError(f'{image}: no embedded kernel configuration found')

    decoder = zlib.decompressobj(wbits=31)
    try:
        actual = decoder.decompress(memoryview(data)[offset + len(start):], len(expected) + 1)
    except zlib.error as error:
        raise InputError(f'{image}: unreadable embedded kernel configuration') from error
    if len(actual) > len(expected):
        return False
    if not decoder.eof or not decoder.unused_data.startswith(b'IKCFG_ED'):
        raise InputError(f'{image}: incomplete embedded kernel configuration')
    return actual == expected


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('config')
    parser.add_argument('fragments', nargs='*', default=[K114S])
    parser.add_argument('--k114s-release', metavar='RELEASE', help='leave out what this older kernel did not have')
    parser.add_argument('--image')
    args = parser.parse_args(argv)
    try:
        actual = parse(args.config)
        if not actual:
            raise InputError(f'{args.config}: no CONFIG_ lines found')
        wanted = merge_fragments(args.fragments)
        if args.k114s_release in PRE_R3P_RELEASES:
            for symbol in ('CONFIG_CAPTURE_PRIVACY', 'CONFIG_CAPTURE_PRIVACY_DEFAULT_MODE', 'CONFIG_NTSYNC'):
                wanted.pop(symbol, None)
        if args.image and not embedded_config_matches(args.image, args.config):
            print(f'validate-config: {args.image}: embedded configuration differs from {args.config}', file=sys.stderr)
            return 1
    except InputError as error:
        print(f'validate-config: {error}', file=sys.stderr)
        return 2
    failures = judge(wanted, actual)
    for line in failures:
        print(f'FAIL {line}')
    print(f"validate-config: {'FAILED' if failures else 'passed'}: {len(wanted)} requirements, {len(failures)} not met")
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
