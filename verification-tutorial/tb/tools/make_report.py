#!/usr/bin/env python3
"""Build a Markdown verification report for one module.

Reads, from the current folder:
    results.xml    test results (written by cocotb)
    coverage.dat   code coverage (written by Verilator when COV=1, optional)
    funcov.json    functional coverage (written by funcov.py, optional)

Usage:  python3 make_report.py --name mini_alu [--source rtl/mini_alu.sv] [--out report.md]
Exit code: 0 if every test passed, 1 otherwise (this is what makes CI go red).
"""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET


def run(cmd):
    """First line of a command's output, or 'unknown' if it fails."""
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
        text = (out.stdout or out.stderr).strip()
        return text.splitlines()[0] if text else "unknown"
    except (OSError, subprocess.SubprocessError):
        return "unknown"


def git_version():
    """Commit under test. The report itself is ignored when checking for local changes."""
    if os.environ.get("GITHUB_SHA"):                 # running on GitHub Actions
        return os.environ["GITHUB_SHA"][:7]
    commit = run(["git", "rev-parse", "--short", "HEAD"])
    if commit == "unknown" or " " in commit:
        return "unknown"
    dirty = subprocess.run(
        ["git", "status", "--porcelain", "--", ":(top)", ":(top,exclude,glob)**/report*.md"],
        capture_output=True, text=True).stdout.strip()
    return commit + (" (+ uncommitted changes)" if dirty else "")


def read_results(path):
    """-> (list of (name, status, simulated time in ns, message), seed)."""
    tests, seed = [], "unknown"
    for case in ET.parse(path).getroot().iter("testcase"):
        props = {p.get("name"): p.get("value") for p in case.iter("property")}
        seed = props.get("random_seed", seed)
        status, message = "PASS", ""
        for tag, label in (("failure", "FAIL"), ("error", "FAIL"), ("skipped", "SKIP")):
            node = case.find(tag)
            if node is not None:
                status = label
                message = (node.get("message") or "").splitlines()[0] if node.get("message") else ""
        tests.append((case.get("name"), status,
                      float(props.get("sim_time_duration", 0)), message))
    return tests, seed


def read_code_coverage(path):
    """-> {kind: (covered, total)} and the list of points never reached."""
    names = {"v_line": "Lines", "v_toggle": "Toggle",
             "v_branch": "Branches", "v_expr": "Expressions", "v_user": "Assertions"}
    stats, missing = {}, []
    with open(path, errors="replace") as f:
        for line in f:
            if not line.startswith("C '"):
                continue
            key, count = line[3:].rsplit("' ", 1)
            fields = dict(re.findall(r"\x01([^\x02]*)\x02([^\x01]*)", key))
            kind = fields.get("page", "?").split("/")[0]
            label = names.get(kind, kind)
            hit, total = stats.get(label, (0, 0))
            covered = int(count) > 0
            stats[label] = (hit + covered, total + 1)
            if not covered:
                src = os.path.basename(fields.get("f", "?"))
                missing.append(f"{src}:{fields.get('l', '?')} "
                               f"({label.lower()}) {fields.get('o', '')}".strip())
    return stats, missing


def pct(hit, total):
    return f"{100.0 * hit / total:.1f} %" if total else "n/a"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--name", required=True, help="name of the module under test")
    ap.add_argument("--source", default="", help="RTL file that was tested")
    ap.add_argument("--out", default="report.md")
    args = ap.parse_args()

    tests, seed = read_results("results.xml")
    n_pass = sum(1 for t in tests if t[1] == "PASS")
    n_fail = sum(1 for t in tests if t[1] == "FAIL")
    n_skip = sum(1 for t in tests if t[1] == "SKIP")
    ok = n_fail == 0 and n_pass > 0

    L = []
    L.append(f"# Verification report: `{args.name}`")
    L.append("")
    L.append(f"**Verdict: {'PASS' if ok else 'FAIL'}** "
             f"({n_pass}/{len(tests)} tests passed)")
    L.append("")

    L.append("## Context")
    L.append("")
    L.append("| | |")
    L.append("|---|---|")
    L.append(f"| Date | {datetime.datetime.now().strftime('%Y-%m-%d %H:%M')} |")
    if args.source:
        L.append(f"| RTL file | `{args.source}` |")
    L.append(f"| Design version (git) | `{git_version()}` |")
    L.append(f"| Simulator | {run(['verilator', '--version'])} |")
    L.append(f"| Test framework | cocotb {run(['cocotb-config', '--version'])} |")
    L.append(f"| Python | {sys.version.split()[0]} |")
    L.append(f"| Random seed | `{seed}` |")
    L.append("")
    L.append(f"To replay this exact simulation: "
             f"`make COCOTB_RANDOM_SEED={seed}`")
    L.append("")

    L.append("## Summary")
    L.append("")
    L.append("| Metric | Result |")
    L.append("|---|---|")
    L.append(f"| Tests passed | {n_pass} / {len(tests)} |")
    L.append(f"| Tests failed | {n_fail} |")
    if n_skip:
        L.append(f"| Tests skipped | {n_skip} |")
    L.append(f"| Simulated time | {round(sum(t[2] for t in tests))} ns |")

    code_missing, func = [], None
    if os.path.exists("coverage.dat"):
        stats, code_missing = read_code_coverage("coverage.dat")
        for label, (hit, total) in sorted(stats.items()):
            L.append(f"| Code coverage, {label.lower()} | "
                     f"{hit} / {total} ({pct(hit, total)}) |")
    else:
        L.append("| Code coverage | not measured (run with `COV=1`) |")
    if os.path.exists("funcov.json"):
        with open("funcov.json") as f:
            func = json.load(f)
        L.append(f"| Functional coverage | {func['covered']} / {func['total']} "
                 f"({func['percent']:.1f} %) |")
    else:
        L.append("| Functional coverage | not measured |")
    L.append("")

    L.append("## Test details")
    L.append("")
    L.append("| Test | Status | Simulated time (ns) |")
    L.append("|---|---|---|")
    for name, status, sim_time, _ in tests:
        L.append(f"| `{name}` | {status} | {round(sim_time)} |")
    L.append("")

    failures = [t for t in tests if t[1] == "FAIL"]
    if failures:
        L.append("## Failures")
        L.append("")
        for name, _, _, message in failures:
            L.append(f"- `{name}`: {message or 'see the simulation log'}")
        L.append("")

    L.append("## Coverage holes")
    L.append("")
    func_missing = func["missing"] if func else []
    if not code_missing and not func_missing:
        L.append("None.")
    for item in code_missing[:50]:
        L.append(f"- code: `{item}`")
    for item in func_missing[:50]:
        L.append(f"- functional: `{item}`")
    hidden = max(0, len(code_missing) - 50) + max(0, len(func_missing) - 50)
    if hidden:
        L.append(f"- ... and {hidden} more")
    L.append("")

    with open(args.out, "w") as f:
        f.write("\n".join(L))
    print(f"Report written to {args.out}: "
          f"{'PASS' if ok else 'FAIL'}, {n_pass}/{len(tests)} tests passed")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
