import unittest

import pandas as pd

from ml.snis import crosscheck, prepare


class SnisTest(unittest.TestCase):
    def test_normalization_keeps_age_dose_and_geography(self):
        source = pd.DataFrame([
            [2023, 1, "020101", "mujer", "dentro", "<1", "3", 100],
            [2023, 1, "020101", "hombre", "fuera", "<1", "3", 20],
            [2023, 1, "020101", "mujer", "dentro", "1", "3", 900],
            [2023, 1, "020101", "mujer", "dentro", "<1", "2", 800],
            [2023, 1, "020105", "mujer", "dentro", "<1", "3", 60],
        ], columns=[
            "gestion", "mes", "municipio_codigo", "sexo", "lugar", "edad_grupo",
            "dosis", "cantidad",
        ])
        source["fecha_inicio"] = "2023-01-01"
        result = prepare(source, "pentavalente")
        self.assertEqual(result.dosis.to_dict(), {
            ("020101", "2023-01-01"): 120, ("020105", "2023-01-01"): 60,
        })
        with self.assertRaisesRegex(ValueError, "repetidos"):
            prepare(pd.concat([source, source.iloc[:1]]), "pentavalente")

    def test_crosscheck_excludes_published_total_from_components(self):
        populations = [
            "BCG DENTRO / MASCULINO", "BCG DENTRO / FEMENINO",
            "BCG FUERA / MASCULINO", "BCG FUERA / FEMENINO", "TOTALES / TOTAL",
        ]
        source = pd.DataFrame([
            (code, 2023, 1, population, value)
            for code in (20101, 20105)
            for population, value in zip(populations, [12, 13, 1, 0, 26])
        ], columns=["municipality_id", "year", "month", "population", "value"])
        series = pd.DataFrame({"dosis": [26, 26]}, index=pd.MultiIndex.from_tuples(
            [("020101", "2023-01-01"), ("020105", "2023-01-01")],
            names=["municipio_codigo", "fecha"],
        ))
        results = crosscheck(source, series)
        self.assertEqual([row["same_total"] for row in results.values()], [1, 1])
        source.loc[source.population.eq(populations[-1]), "value"] = 52
        with self.assertRaisesRegex(ValueError, "no coincide"):
            crosscheck(source, series)


if __name__ == "__main__":
    unittest.main()
