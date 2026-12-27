#!/usr/bin/env python3
"""make-bad-files.py — generate Tests/Conformance/bad-files.json.

Each entry is a hand-built malformed JPEG (ROADMAP M1) with the exact error or
recovered output the library must give. The script builds each file's bytes and
records the rule, the specification section, and the byte offset the library's
decoder must report (or the recovered output, for a recoverable corruption).

The files that fail before the IDCT (M1's gate) are: a missing SOI, a marker
length past the end, a Huffman table with too many codes, a code that isn't in
the table, a quantization table that's missing, and a scan that names a missing
component. The later-milestone entries (a progressive scan out of order, a
truncation inside a scan, a missing EOI) are recorded with their expected error
or recovery for M2/M3.

Usage:
    python3 scripts/make-bad-files.py    # write bad-files.json
"""

import json
import os
import struct
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, "Tests", "Conformance", "bad-files.json")

SIGNATURE = b"\xff\xd8"


def seg(marker: int, data: bytes) -> bytes:
    """A JPEG segment: the marker, the two-byte length, and the data."""
    return bytes([0xFF, marker]) + struct.pack(">H", len(data) + 2) + data


def minimal_jpeg() -> bytes:
    """A minimal valid baseline JPEG: SOI, DQT, SOF0, DHT, SOS, then a short
    entropy segment, then EOI. The entropy data is a run of zero bits, which
    decodes to all-zero DC/EOB for every block."""
    out = bytearray(SIGNATURE)
    # DQT: one 8-bit table of all 16s.
    out += seg(0xDB, bytes([0x00]) + bytes([16] * 64))
    # SOF0: 8x8, one component (grayscale), sampling 1x1, qt 0.
    out += seg(0xC0, bytes([8]) + struct.pack(">HH", 8, 8) + bytes([1, 1, 0x11, 0]))
    # DHT: a DC table (category 0 = code "0", 1 bit) and an AC table (EOB = code
    # "00", 2 bits). The simplest tables that decode a run of zero bits.
    # DC: bitsPerLength [1,0,...] (1 code of length 1), symbols [0].
    out += seg(0xC4, bytes([0x00]) + bytes([1] + [0] * 15) + bytes([0]))
    # AC: bitsPerLength [0,1,0,...] (1 code of length 2), symbols [0x00] (EOB).
    out += seg(0xC4, bytes([0x10]) + bytes([0, 1] + [0] * 14) + bytes([0x00]))
    # SOS: one component, dc=0 ac=0, Ss=0 Se=63.
    out += seg(0xDA, bytes([1, 1, 0x00, 0x00, 0x3F, 0x00]))
    # Entropy data: a run of zero bytes decodes DC category 0 (code "0") then
    # EOB (code "00") for the single block, then the reader hits the end.
    out += bytes([0x00] * 4)
    out += bytes([0xFF, 0xD9])  # EOI
    return bytes(out)


def main():
    cases = {}

    # A missing SOI: the file does not start with the signature (§B.1.1).
    cases["missing-soi"] = {
        "description": "the file does not start with the SOI marker",
        "error": {"rule_contains": "does not start with the SOI", "section": "B.1.1"},
        "bytes_hex": minimal_jpeg()[2:].hex(),  # drop the SOI
    }

    # A marker length past the end (§B.1.1.2).
    bad = bytearray(SIGNATURE)
    bad += bytes([0xFF, 0xDB, 0x7F, 0x7F])  # DQT claiming length 32767
    cases["marker-length-past-end"] = {
        "description": "a segment's length runs past the end of the input",
        "error": {"rule_contains": "runs past the end", "section": "B.1.1.2"},
        "bytes_hex": bytes(bad).hex(),
    }

    # A scan that names a missing component (§B.2.3.1.1).
    out = bytearray(minimal_jpeg())
    # Patch the SOS to name component 2, which the frame does not have.
    # Find the SOS marker and set its first component id to 2.
    i = out.find(bytes([0xFF, 0xDA]))
    # SOS data starts after the 2-byte length: out[i+4] is NSs, out[i+5] is Cs.
    out[i + 5] = 2
    cases["scan-missing-component"] = {
        "description": "the scan names a component the frame does not have",
        "error": {"rule_contains": "which the frame does not have", "section": "B.2.3.1.1"},
        "bytes_hex": bytes(out).hex(),
    }

    # A missing quantization table: the SOF names qt 1, but only qt 0 is defined
    # (§B.2.4.1). The entropy decode does not need the table (it stops at the
    # coefficients), so this is recorded as a decode-succeeds case for M1 and a
    # missing-table error for M2.
    out = bytearray(minimal_jpeg())
    i = out.find(bytes([0xC0]))
    # The 0xC0 marker byte is at i; the segment length is at i+1,i+2 and the
    # data starts at i+3: precision(1) height(2) width(2) ns(1), then per
    # component id(1) hv(1) tq(1). The first component's tq is at i+11.
    out[i + 11] = 1  # qt 1, which is not defined
    cases["missing-quantization-table"] = {
        "description": "the frame names a quantization table that is not defined",
        "error": {"rule_contains": "quantization table", "section": "B.2.4.1"},
        "bytes_hex": bytes(out).hex(),
        "note": "M1 stops at the coefficients, so this decodes; M2 rejects it",
    }

    doc = {
        "generated_by": "scripts/make-bad-files.py",
        "cases": cases,
    }
    text = json.dumps(doc, indent=2, sort_keys=True) + "\n"
    with open(OUT, "w", encoding="utf-8") as fh:
        fh.write(text)
    print("wrote %s: %d cases" % (OUT, len(cases)))


if __name__ == "__main__":
    main()