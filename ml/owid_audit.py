"""Compare repository dates and doses with the archived OWID series."""
import argparse
import hashlib
import json
from pathlib import Path

import pandas as pd

from .data import load_series


def verify(local_path, upstream_path, locations_path):
    local, _ = load_series(local_path)
    upstream = pd.read_csv(upstream_path)
    bolivia = upstream.loc[upstream.iso_code.eq("BOL")].set_index("date")
    bolivia.index = pd.PeriodIndex(bolivia.index, freq="D")
    comparable = bolivia.reindex(local.index)
    observed = local.notna()
    raw = comparable.daily_vaccinations_raw
    smooth = comparable.daily_vaccinations
    metadata = pd.read_csv(locations_path).set_index("iso_code").loc["BOL"]
    differences = observed & local.ne(raw)
    return {
        "owid_snapshot_sha256": hashlib.sha256(upstream_path.read_bytes()).hexdigest(),
        "locations_sha256": hashlib.sha256(locations_path.read_bytes()).hexdigest(),
        "local_observed": int(observed.sum()),
        "matches_daily_vaccinations_raw": int((observed & local.eq(raw)).sum()),
        "matches_daily_vaccinations_smoothed": int((observed & local.eq(smooth)).sum()),
        "observed_raw_disagreements": [
            {"date": str(period), "local": int(local.loc[period]),
             "owid_raw": int(raw.loc[period]) if pd.notna(raw.loc[period]) else None}
            for period in local.index[differences]
        ],
        "calendar_gaps_with_upstream_raw": [
            str(period) for period in local.index[~observed & raw.notna()]
        ],
        "upstream_last_observation_date": metadata["last_observation_date"],
        "upstream_source_name": metadata["source_name"],
        "upstream_source_website": metadata["source_website"],
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("owid", type=Path)
    parser.add_argument("locations", type=Path)
    args = parser.parse_args()
    print(json.dumps(verify(args.csv, args.owid, args.locations), indent=2, ensure_ascii=False))
