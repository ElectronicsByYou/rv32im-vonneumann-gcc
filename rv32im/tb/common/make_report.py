#!/usr/bin/env python3
"""Assemble le rapport de verification d'un module en Markdown.

Lit, dans le dossier courant :
    results.xml    resultats des tests (cocotb)
    coverage.dat   couverture de code (Verilator, optionnel)
    funcov.json    couverture fonctionnelle (optionnel)

Usage : python3 make_report.py --name alu [--out report.md]
Code de retour : 0 si tous les tests passent, 1 sinon.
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
    """Sortie d'une commande, ou 'inconnu' si elle echoue."""
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
        text = (out.stdout or out.stderr).strip()
        return text.splitlines()[0] if text else "inconnu"
    except (OSError, subprocess.SubprocessError):
        return "inconnu"


def git_version():
    """Commit teste. Le rapport lui-meme est ignore pour juger si le depot est modifie."""
    if os.environ.get("GITHUB_SHA"):                 # execution sur GitHub Actions
        return os.environ["GITHUB_SHA"][:7]
    commit = run(["git", "rev-parse", "--short", "HEAD"])
    if commit == "inconnu" or " " in commit:
        return "inconnu"
    dirty = subprocess.run(
        ["git", "status", "--porcelain", "--", ":(top)", ":(top,exclude,glob)**/report.md"],
        capture_output=True, text=True).stdout.strip()
    return commit + (" (+ modifications non commitees)" if dirty else "")


def read_results(path):
    """-> (liste de (nom, statut, temps simule ns, message), graine)."""
    tests, seed = [], "inconnue"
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
    """-> {type: (couverts, total)} et liste des points jamais atteints."""
    names = {"v_line": "Lignes", "v_toggle": "Basculements (toggle)",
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
    ap.add_argument("--name", required=True, help="nom du module teste")
    ap.add_argument("--out", default="report.md")
    args = ap.parse_args()

    tests, seed = read_results("results.xml")
    n_pass = sum(1 for t in tests if t[1] == "PASS")
    n_fail = sum(1 for t in tests if t[1] == "FAIL")
    n_skip = sum(1 for t in tests if t[1] == "SKIP")
    ok = n_fail == 0 and n_pass > 0

    L = []
    L.append(f"# Rapport de verification : `{args.name}`")
    L.append("")
    L.append(f"**Verdict : {'CONFORME' if ok else 'NON CONFORME'}** "
             f"({n_pass}/{len(tests)} tests passes)")
    L.append("")

    L.append("## Contexte")
    L.append("")
    L.append("| | |")
    L.append("|---|---|")
    L.append(f"| Date | {datetime.datetime.now().strftime('%Y-%m-%d %H:%M')} |")
    L.append(f"| Version du design (git) | `{git_version()}` |")
    L.append(f"| Simulateur | {run(['verilator', '--version'])} |")
    L.append(f"| Framework de test | cocotb {run(['cocotb-config', '--version'])} |")
    L.append(f"| Python | {sys.version.split()[0]} |")
    L.append(f"| Graine aleatoire | `{seed}` |")
    L.append("")
    L.append(f"Pour rejouer cette simulation a l'identique : "
             f"`make COCOTB_RANDOM_SEED={seed}`")
    L.append("")

    L.append("## Synthese")
    L.append("")
    L.append("| Indicateur | Resultat |")
    L.append("|---|---|")
    L.append(f"| Tests passes | {n_pass} / {len(tests)} |")
    L.append(f"| Tests en echec | {n_fail} |")
    if n_skip:
        L.append(f"| Tests ignores | {n_skip} |")
    L.append(f"| Temps simule | {int(sum(t[2] for t in tests))} ns |")

    code_missing, func = [], None
    if os.path.exists("coverage.dat"):
        stats, code_missing = read_code_coverage("coverage.dat")
        for label, (hit, total) in sorted(stats.items()):
            L.append(f"| Couverture de code, {label.lower()} | "
                     f"{hit} / {total} ({pct(hit, total)}) |")
    else:
        L.append("| Couverture de code | non mesuree (lancer avec `COV=1`) |")
    if os.path.exists("funcov.json"):
        with open("funcov.json") as f:
            func = json.load(f)
        L.append(f"| Couverture fonctionnelle | {func['covered']} / {func['total']} "
                 f"({func['percent']:.1f} %) |")
    else:
        L.append("| Couverture fonctionnelle | non mesuree |")
    L.append("")

    L.append("## Detail des tests")
    L.append("")
    L.append("| Test | Statut | Temps simule (ns) |")
    L.append("|---|---|---|")
    for name, status, sim_time, _ in tests:
        L.append(f"| `{name}` | {status} | {int(sim_time)} |")
    L.append("")

    failures = [t for t in tests if t[1] == "FAIL"]
    if failures:
        L.append("## Echecs")
        L.append("")
        for name, _, _, message in failures:
            L.append(f"- `{name}` : {message or 'voir le log de simulation'}")
        L.append("")

    L.append("## Trous de couverture")
    L.append("")
    func_missing = func["missing"] if func else []
    if not code_missing and not func_missing:
        L.append("Aucun.")
    for item in code_missing[:50]:
        L.append(f"- code : `{item}`")
    for item in func_missing[:50]:
        L.append(f"- fonctionnel : `{item}`")
    hidden = max(0, len(code_missing) - 50) + max(0, len(func_missing) - 50)
    if hidden:
        L.append(f"- ... et {hidden} autre(s)")
    L.append("")

    with open(args.out, "w") as f:
        f.write("\n".join(L))
    print(f"Rapport ecrit dans {args.out} : "
          f"{'CONFORME' if ok else 'NON CONFORME'}, {n_pass}/{len(tests)} tests")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())