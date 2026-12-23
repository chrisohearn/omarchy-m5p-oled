#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Check a resolved kernel .config against one or more requirement fragments.

    build/validate-config.py [options] CONFIG FRAGMENT [FRAGMENT ...]
    build/validate-config.py [options] --k114s-release RELEASE CONFIG

CONFIG is a resolved configuration: a build tree's .config, /proc/config.gz, or any
file in that format (a .gz is read as gzip). Each FRAGMENT is a Kconfig merge fragment
such as patches/linux/config/k114s-r3.config.

--k114s-release selects both K114s fragments for the kernel release string from
include/config/kernel.release or the package's module directory. Only the known
pre-r3p packages use the earlier requirements. Explicit fragments always apply in full.

Kconfig drops a requested option without an error when one of its dependencies is off
or the symbol does not exist in the tree. This script is the check that nothing asked
for was lost that way. It follows the method of betizzel/omarchy-m5's validate-config.py
(installer/recipes/linux-aurora-j714s) and adds: several fragments, "m or better",
"must stay off", a gzip reader and a machine-readable report.

How a fragment line is judged:

    CONFIG_FOO=y              FOO must be y
    CONFIG_FOO=m              FOO must be m, or y (built in is accepted and counted;
                              --verbose lists them, --exact refuses them;
                              the display driver may never be built in)
    CONFIG_FOO="text" / =123  FOO must have exactly that value
    # CONFIG_FOO is not set   FOO must be off or absent

Any other line starting with '#' is a comment. A symbol requested with two different
values (in one fragment or across fragments) is an error in the fragments themselves.

With --image, also require the raw kernel Image to embed the same configuration.

Exit status: 0 all requirements hold, 1 at least one does not, 2 usage or input error.
"""
import argparse
import gzip
import json
import re
import sys
import zlib
from pathlib import Path

ASSIGN = re.compile(r'^(CONFIG_[A-Za-z0-9_]+)=(.*)$')
UNSET = re.compile(r'^# (CONFIG_[A-Za-z0-9_]+) is not set$')

# These are the releases checked by the packaging scripts before r3p. Match the
# complete release, independent of slot, environment overrides and config contents.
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
    except OSError as error:
        raise InputError(f'{path}: {error.strerror}') from error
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
    """Union of the fragments. Returns ({name: (value, path)}, [conflict text])."""
    wanted, conflicts = {}, []
    for path in paths:
        for name, value in parse(path, fragment=True).items():
            if name in wanted and wanted[name][0] != value:
                conflicts.append(f'{name}: {wanted[name][1]} wants {wanted[name][0]}, '
                                 f'{path} wants {value}')
                continue
            wanted[name] = (value, str(path))
    return wanted, conflicts


def judge(wanted, actual, exact=False):
    """Compare. Returns (failures, promoted): lists of dicts."""
    failures, promoted = [], []
    for name, (value, source) in wanted.items():
        got = actual.get(name, 'n')
        shown = got if name in actual else 'absent'
        if got == value:
            continue
        if value == 'm' and got == 'y' and not exact and name not in MODULE_ONLY:
            promoted.append({'option': name, 'wanted': value, 'got': got, 'fragment': source})
            continue
        failures.append({'option': name, 'wanted': value, 'got': shown, 'fragment': source})
    return failures, promoted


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
    parser = argparse.ArgumentParser(
        description='Check a resolved kernel .config against requirement fragments.',
        epilog='Exit status: 0 pass, 1 a requirement is not met, 2 usage or input error.')
    parser.add_argument('config', help='resolved configuration (.config, or a .gz such as /proc/config.gz)')
    parser.add_argument('fragments', nargs='*', metavar='fragment', help='requirement fragment(s)')
    parser.add_argument('--k114s-release', metavar='RELEASE',
                        help='use the K114s fragments for this kernel release instead of explicit fragments')
    parser.add_argument('--image', help='verify the raw kernel Image embeds this exact configuration')
    parser.add_argument('--exact', action='store_true',
                        help='refuse y where a fragment asks for m')
    parser.add_argument('--json', action='store_true', help='print the result as JSON')
    parser.add_argument('--quiet', action='store_true', help='print failures only')
    parser.add_argument('--verbose', action='store_true',
                        help='also list each option that is built in where m was requested')
    args = parser.parse_args(argv)
    if args.k114s_release is not None:
        if args.fragments or not args.k114s_release:
            parser.error('--k114s-release requires a release and no explicit fragments')
        root = Path(__file__).resolve().parents[1] / 'patches' / 'linux' / 'config'
        args.fragments = [str(root / 'k114s-required.config'), str(root / 'k114s-r3.config')]
    elif not args.fragments:
        parser.error('provide requirement fragments or --k114s-release')

    try:
        actual = parse(args.config)
        wanted, conflicts = merge_fragments(args.fragments)
        if args.k114s_release in PRE_R3P_RELEASES:
            for symbol in ('CONFIG_CAPTURE_PRIVACY', 'CONFIG_CAPTURE_PRIVACY_DEFAULT_MODE', 'CONFIG_NTSYNC'):
                wanted.pop(symbol, None)
        if args.image and not embedded_config_matches(args.image, args.config):
            message = f'{args.image}: embedded configuration differs from {args.config}'
            if args.json:
                print(json.dumps({'config': args.config, 'fragments': args.fragments,
                                  'checked': 0, 'failures': [],
                                  'built_in_where_module_requested': [],
                                  'image_error': message, 'pass': False}, indent=2))
            else:
                print(f'validate-config: {message}', file=sys.stderr)
            return 1
    except InputError as error:
        print(f'validate-config: {error}', file=sys.stderr)
        return 2
    if not actual:
        print(f'validate-config: {args.config}: no CONFIG_ lines found', file=sys.stderr)
        return 2
    if conflicts:
        for text in conflicts:
            print(f'validate-config: fragments disagree: {text}', file=sys.stderr)
        return 2

    failures, promoted = judge(wanted, actual, exact=args.exact)
    if args.json:
        print(json.dumps({'config': args.config, 'fragments': args.fragments,
                          'checked': len(wanted), 'failures': failures,
                          'built_in_where_module_requested': promoted,
                          'pass': not failures}, indent=2))
        return 1 if failures else 0

    for item in failures:
        print(f"FAIL {item['option']}: wanted {item['wanted']}, got {item['got']} "
              f"({item['fragment']})")
    if args.verbose:
        for item in promoted:
            print(f"note {item['option']}: asked for m, is built in (y)")
    status = 'FAILED' if failures else 'passed'
    if failures or not args.quiet:
        print(f'validate-config: {status}: {len(wanted)} requirements, {len(failures)} not met, '
              f'{len(promoted)} built in where a module was requested')
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
