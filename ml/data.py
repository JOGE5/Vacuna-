"""Read and audit regular, single-indicator time series."""
import hashlib
from datetime import date

import numpy as np
import pandas as pd


def load_series(path, frequency="D"):
    raw = pd.read_csv(path, dtype={"fecha": str})
    if not {"fecha", "dosis"} <= set(raw):
        raise ValueError("Se requieren las columnas fecha y dosis")
    if raw.empty:
        raise ValueError("Serie vacía")
    dates = []
    for value in raw.fecha:
        if not isinstance(value, str):
            raise ValueError("Fecha ausente")
        day = date.fromisoformat(value)
        if day.isoformat() != value or (frequency == "M" and day.day != 1):
            raise ValueError("Use YYYY-MM-DD y el primer día para series mensuales")
        dates.append(day)
    index = pd.PeriodIndex(dates, freq=frequency)
    values = pd.to_numeric(raw.dosis, errors="raise").to_numpy(dtype=float)
    if index.has_duplicates or not np.isfinite(values).all():
        raise ValueError("Fechas duplicadas o dosis ausentes/no finitas")
    if ((values < 0) | (values != np.floor(values))).any():
        raise ValueError("Las dosis deben ser enteros no negativos")
    if "unit" in raw and not raw["unit"].eq("doses").all():
        raise ValueError("La unidad esperada es doses")
    calendar = pd.period_range(index.min(), index.max(), freq=frequency)
    series = pd.Series(values, index=index, name="actual").reindex(calendar)
    return series, audit(path, series)


def audit(path, series):
    observed = series.dropna()
    return {
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "start": str(series.index[0]),
        "end": str(series.index[-1]),
        "calendar_periods": len(series),
        "observed": len(observed),
        "missing_periods": [str(p) for p in series.index[series.isna()]],
        "zeros": int(observed.eq(0).sum()),
        "min_doses": int(observed.min()),
        "median_doses": float(observed.median()),
        "max_doses": int(observed.max()),
    }
