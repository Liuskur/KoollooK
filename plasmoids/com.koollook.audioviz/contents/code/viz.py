#!/usr/bin/env python3
"""PCM (s16le mono) on stdin -> space-separated bar heights per chunk.

Robustness: bad/missing args fall back to defaults instead of a
traceback, bar count/sensitivity are clamped, and a closed stdout
(widget removed, pipe broken) exits quietly.
"""
import math
import os
import struct
import sys


def _clamped_int(argv, index, default, lo, hi):
    try:
        value = int(float(argv[index]))
    except (IndexError, TypeError, ValueError, OverflowError):
        return default
    return max(lo, min(hi, value))


def main():
    bars = _clamped_int(sys.argv, 1, 48, 1, 256)
    sens = _clamped_int(sys.argv, 2, 40, 1, 200) / 25.0
    chunk = 1024
    while True:
        try:
            data = sys.stdin.buffer.read(chunk * 2)
        except OSError:
            return 0
        if not data:
            return 0
        n = len(data) // 2
        if n == 0:
            continue
        samp = struct.unpack("<" + str(n) + "h", data[: n * 2])
        step = max(1, n // bars)
        vals = []
        for i in range(bars):
            sl = samp[i * step : (i + 1) * step]
            if not sl:
                vals.append(0.0)
                continue
            rms = math.sqrt(sum(x * x for x in sl) / len(sl)) / 32768.0
            vals.append(max(0.0, min(1.0, rms * sens)))
        try:
            sys.stdout.write(" ".join("%.3f" % v for v in vals) + "\n")
            sys.stdout.flush()
        except (BrokenPipeError, OSError):
            # Reader went away; silence the interpreter-shutdown flush too.
            try:
                devnull = os.open(os.devnull, os.O_WRONLY)
                os.dup2(devnull, sys.stdout.fileno())
            except OSError:
                pass
            return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
