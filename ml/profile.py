"""Measure local CPU fit and prediction of the national h=1 lagged forest."""
import argparse
import json
import platform
from pathlib import Path
from time import perf_counter

import numpy as np
import pandas as pd
from threadpoolctl import threadpool_limits

from .benchmark import estimator, features
from .data import load_series


def distribution(samples):
    return {
        "samples": len(samples),
        "p50_ms": float(np.percentile(samples, 50)),
        "p95_ms": float(np.percentile(samples, 95)),
    }


def measure(path):
    series, _ = load_series(path)
    frame, _ = features(series, 1, 0, 7)
    cutoff = pd.Period("2022-06-11", freq="D")
    train = series.loc[:cutoff].dropna()
    train_features = frame.loc[train.index]
    one_row = frame.loc[[cutoff + 1]]
    fitting, prediction = [], []
    with threadpool_limits(limits=1):
        for _ in range(10):
            start = perf_counter()
            model = estimator("rf_lags_d12").fit(train_features, train)
            fitting.append((perf_counter() - start) * 1000)
        model.predict(one_row)
        for _ in range(100):
            start = perf_counter()
            model.predict(one_row)
            prediction.append((perf_counter() - start) * 1000)
    return {
        "platform": platform.platform(),
        "python": platform.python_version(),
        "model": "rf_lags_d12", "threads": 1, "training_rows": len(train),
        "features": len(frame.columns), "prediction_batch": len(one_row),
        "fit": distribution(fitting), "predict": distribution(prediction),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    args = parser.parse_args()
    print(json.dumps(measure(args.csv), indent=2))
