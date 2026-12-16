#!/usr/bin/env python3
"""Repeat the Jetson CPU benchmark and write one combined CSV to stdout."""

import argparse
import csv
import os
import subprocess
import sys
from pathlib import Path


DEFAULT_TRIALS = (100, 200, 500, 1000, 2000, 5000)
COLUMNS = (
    "mode,stage,mean_ms,median_ms,mean_based_fps,median_based_fps,"
    "median_speedup,median_efficiency_pct"
).split(",")
EXPECTED_ROWS = {
    (mode, stage)
    for mode in ("serial", "1", "2", "3", "4", "6")
    for stage in ("grayscale", "sobel", "combined")
}


def positive_integer(value):
    """Parse a strictly positive trial or run count for argparse."""
    try:
        number = int(value)
    except ValueError:
        raise argparse.ArgumentTypeError("enter a positive integer") from None
    if number < 1:
        raise argparse.ArgumentTypeError("enter a positive integer")
    return number


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path, help="RGB888 raw input image")
    parser.add_argument("-n", "--runs", type=positive_integer, default=10,
                        help="repetitions per trial count (default: 10)")
    parser.add_argument("--trials", nargs="+", type=positive_integer,
                        default=DEFAULT_TRIALS,
                        help="trial counts (default: 100 200 500 1000 2000 5000)")
    parser.add_argument("--benchmark", type=Path, default=Path("benchmark_cpu"),
                        help="path to benchmark_cpu (default: ./benchmark_cpu)")
    args = parser.parse_args()
    if not args.image.is_file():
        parser.error(f"input image not found: {args.image}")
    if not args.benchmark.is_file() or not os.access(args.benchmark, os.X_OK):
        parser.error(f"benchmark executable not found or not executable: {args.benchmark}")
    if len(set(args.trials)) != len(args.trials):
        parser.error("trial counts must be unique")

    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["trials", "run", *COLUMNS])
    for trials in args.trials:
        for run in range(1, args.runs + 1):
            print(f"{trials} trials, run {run}/{args.runs}", file=sys.stderr, flush=True)
            try:
                result = subprocess.run(
                    [str(args.benchmark.resolve()), str(args.image), str(trials), "all"],
                    stdout=subprocess.PIPE, text=True, check=False,
                    env={**os.environ, "LC_ALL": "C"},
                )
            except OSError as error:
                print(f"Could not start benchmark: {error}", file=sys.stderr)
                return 1

            # The executable can print a run preamble before the CSV header.
            rows = []
            found_header = False
            for line in result.stdout.splitlines():
                fields = line.split(",")
                if fields == COLUMNS:
                    found_header = True
                elif found_header and len(fields) == len(COLUMNS) and tuple(fields[:2]) in EXPECTED_ROWS:
                    rows.append(fields)
                elif line:
                    print(line, file=sys.stderr)

            if result.returncode:
                print(f"Benchmark exited with status {result.returncode}", file=sys.stderr)
                return 1
            if len(rows) != len(EXPECTED_ROWS) or {tuple(row[:2]) for row in rows} != EXPECTED_ROWS:
                print("Benchmark output is missing rows or contains duplicate rows", file=sys.stderr)
                return 1
            writer.writerows([trials, run, *row] for row in rows)
            sys.stdout.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main())
