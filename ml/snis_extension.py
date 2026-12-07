"""Normalize two previously untested vaccines at their documented monthly grain."""
import argparse
import hashlib
import json
from pathlib import Path

import pandas as pd

from .snis import MUNICIPALITIES, prepare

PRODUCTS = {
    "rotavirus": {"age": "<1", "first_year": 2015, "dose": "2"},
    "srp": {"age": "1", "first_year": 2018, "dose": "1"},
    "neumococo": {"age": "<1", "first_year": 2015, "dose": "3"},
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def normalize(source, output):
    output.mkdir(parents=True, exist_ok=True)
    audit = {}
    for product, definition in PRODUCTS.items():
        parquet, metadata = source / f"{product}.parquet", source / f"{product}.json"
        original = pd.read_parquet(parquet)
        dictionary = json.loads(metadata.read_text(encoding="utf-8"))
        aggregate = prepare(original, product, **definition)
        for code, name in MUNICIPALITIES.items():
            local = aggregate.loc[code]
            target = output / f"{product}_{code}.csv"
            normalized = local[["dosis"]].assign(unit="doses")
            normalized.to_csv(target)
            calendar = pd.period_range(local.index[0], local.index[-1], freq="M")
            missing = calendar.difference(pd.PeriodIndex(local.index, freq="M"))
            audit[target.stem] = {
                "scope": "municipality", "frequency": "M", "municipality": name, "municipality_snis": code,
                "definition": definition, "raw_rows": len(original), "months": len(local),
                "incomplete_components": int(local.components.lt(4).sum()),
                "first_period": str(calendar[0]), "last_period": str(calendar[-1]),
                "missing_periods": [str(period) for period in missing],
                "source_sha256": sha(parquet), "dictionary_sha256": sha(metadata),
                "normalized_sha256": sha(target), "licences_declared": dictionary.get("licenses"),
                "sources": dictionary.get("sources"),
            }
    return audit


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(normalize(args.source, args.out), indent=2, ensure_ascii=False))
