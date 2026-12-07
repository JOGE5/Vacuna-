"""Normalize selected monthly PAI series and cross-check the common 301a subset."""
import argparse
import hashlib
import json
from pathlib import Path

import pandas as pd

MUNICIPALITIES = {"020101": "LA PAZ", "020105": "EL ALTO"}
PRODUCTS = {"bcg": None, "pentavalente": "3"}
SURVEY_POPULATION = {
    "BCG DENTRO / MASCULINO", "BCG DENTRO / FEMENINO",
    "BCG FUERA / MASCULINO", "BCG FUERA / FEMENINO", "TOTALES / TOTAL",
}


def prepare(frame, product, *, age="<1", first_year=2015, dose=None):
    if product in PRODUCTS:
        dose = PRODUCTS[product]
    subset = frame.loc[
        frame.municipio_codigo.isin(MUNICIPALITIES)
        & frame.gestion.between(first_year, 2025)
        & frame.edad_grupo.eq(age)
    ].copy()
    if dose is not None:
        subset = subset.loc[subset.dosis.eq(dose)].copy()
    if subset.empty:
        raise ValueError(f"No hay observaciones elegibles para {product}")
    if subset.duplicated(["gestion", "mes", "municipio_codigo", "sexo", "lugar"]).any():
        raise ValueError(f"Componentes repetidos en {product}")
    if not subset.sexo.isin(["mujer", "hombre"]).all() or not subset.lugar.isin(["dentro", "fuera"]).all():
        raise ValueError(f"Dimensiones no comparables en {product}")
    if not pd.api.types.is_integer_dtype(subset.cantidad) or not subset.cantidad.ge(0).all():
        raise ValueError(f"Dosis inválidas en {product}")
    dates = pd.to_datetime({"year": subset.gestion, "month": subset.mes, "day": 1})
    if not dates.eq(pd.to_datetime(subset.fecha_inicio)).all():
        raise ValueError(f"Fecha y año/mes inconsistentes en {product}")
    subset["fecha"] = dates.dt.strftime("%Y-%m-%d")
    return subset.groupby(["municipio_codigo", "fecha"]).cantidad.agg(
        dosis="sum", components="size",
    )


def crosscheck(source, series):
    source = source.loc[source.municipality_id.isin([int(code) for code in MUNICIPALITIES])].copy()
    if set(source.population) != SURVEY_POPULATION:
        raise ValueError("Categorías 301a BCG no reconocidas")
    if source.duplicated(["municipality_id", "year", "month", "population"]).any():
        raise ValueError("Componentes 301a repetidos")
    source["municipio_codigo"] = source.municipality_id.astype(str).str.zfill(6)
    source["fecha"] = pd.to_datetime(
        {"year": source.year, "month": source.month, "day": 1}
    ).dt.strftime("%Y-%m-%d")
    grouped = source.pivot(index=["municipio_codigo", "fecha"], columns="population", values="value")
    totals = grouped["TOTALES / TOTAL"]
    details = grouped.drop(columns=totals.name)
    if grouped.isna().any().any() or not details.sum(axis=1).eq(totals).all():
        raise ValueError("El total 301a no coincide con sus componentes")
    joined = totals.to_frame("publication_301a").join(series[["dosis"]], how="outer")
    overlap = joined.dropna()
    checks = {}
    for code in MUNICIPALITIES:
        comparable = overlap.loc[code]
        checks[code] = {
            "months": len(comparable),
            "same_total": int(comparable.dosis.eq(comparable.publication_301a).sum()),
            "snis_doses": int(comparable.dosis.sum()),
            "publication_301a_doses": int(comparable.publication_301a.sum()),
        }
    return checks


def run(inputs, output):
    files = {name: inputs / name for name in (
        "bcg.parquet", "pentavalente.parquet", "municipios.parquet", "301-bcg-2023.csv",
    )}
    municipality = pd.read_parquet(files["municipios.parquet"])
    names = municipality.set_index("municipio_codigo").municipio
    if names.loc[list(MUNICIPALITIES)].to_dict() != MUNICIPALITIES:
        raise ValueError("Los códigos no corresponden al padrón SNIS")
    output.mkdir(parents=True, exist_ok=True)
    report = {
        "hashes": {name: hashlib.sha256(path.read_bytes()).hexdigest() for name, path in files.items()},
        "series": {},
    }
    for product in PRODUCTS:
        frame = pd.read_parquet(files[f"{product}.parquet"])
        series = prepare(frame, product)
        if product == "bcg":
            report["bcg_2023_crosscheck"] = crosscheck(
                pd.read_csv(files["301-bcg-2023.csv"]), series
            )
        for code in MUNICIPALITIES:
            local = series.loc[code]
            normalized = local[["dosis"]].assign(unit="doses")
            path = output / f"{product}_{code}.csv"
            normalized.to_csv(path)
            report["series"][path.stem] = {
                "scope": "municipality", "municipality_snis": code,
                "municipality_name": MUNICIPALITIES[code], "frequency": "monthly",
                "product": product, "age": "under_one_year", "dose_number": PRODUCTS[product],
                "monthly_periods": len(local),
                "months_with_fewer_than_four_positive_components": int(local.components.lt(4).sum()),
                "normalized_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                "annual_totals": local.groupby(local.index.str[:4]).dosis.sum().to_dict(),
            }
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    print(json.dumps(run(args.inputs, args.out), indent=2, ensure_ascii=False))
