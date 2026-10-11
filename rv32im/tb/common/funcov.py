"""Couverture fonctionnelle minimale, reutilisable par tous les testbenchs.

Usage :
    cov = FunctionalCoverage("alu")
    cov.declare("add.result_zero")      # une situation qu'on veut avoir vue
    cov.hit("add.result_zero")          # appele quand elle se produit
    cov.report(log)                     # resume + fichier funcov.json
"""
import json


class FunctionalCoverage:
    def __init__(self, name):
        self.name = name
        self.bins = {}                  # nom de la situation -> nombre d'occurrences

    def declare(self, bin_name):
        self.bins.setdefault(bin_name, 0)

    def hit(self, bin_name):
        if bin_name not in self.bins:
            raise KeyError(f"situation non declaree : {bin_name}")
        self.bins[bin_name] += 1

    @property
    def total(self):
        return len(self.bins)

    @property
    def covered(self):
        return sum(1 for n in self.bins.values() if n > 0)

    @property
    def percent(self):
        return 100.0 * self.covered / self.total if self.total else 100.0

    def missing(self):
        return sorted(b for b, n in self.bins.items() if n == 0)

    def report(self, log, path="funcov.json"):
        log.info(f"Couverture fonctionnelle {self.name} : "
                 f"{self.covered}/{self.total} ({self.percent:.1f} %)")
        for b in self.missing():
            log.warning(f"  jamais observe : {b}")
        with open(path, "w") as f:
            json.dump({"name": self.name, "total": self.total,
                       "covered": self.covered, "percent": round(self.percent, 2),
                       "missing": self.missing(), "bins": self.bins}, f, indent=2)