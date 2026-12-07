"""Independent what-if calculations with doses as the common unit."""
import argparse
import json
from dataclasses import dataclass
from math import isfinite
from pathlib import Path


@dataclass(frozen=True)
class Scenario:
    scenario_id: str
    demand: int | None = None
    demand_unit: str = "doses"
    usable_stock_doses: int | None = None
    committed_doses: int | None = None
    capacity_doses: int | None = None
    confirmed_inbound_doses: int | None = None
    mean_daily_consumption_doses: float | None = None
    lead_time_days: int | None = None
    safety_stock_doses: int | None = None

    def __post_init__(self):
        if not self.scenario_id:
            raise ValueError("Falta el identificador del escenario")
        if self.demand_unit not in {"doses", "people"}:
            raise ValueError("Unidad de demanda desconocida")
        for field in (
            "demand", "usable_stock_doses", "committed_doses", "capacity_doses",
            "confirmed_inbound_doses", "lead_time_days", "safety_stock_doses",
        ):
            value = getattr(self, field)
            if value is not None and (type(value) is not int or value < 0):
                raise ValueError(f"{field} debe ser un entero no negativo")
        value = self.mean_daily_consumption_doses
        if value is not None and (type(value) not in {float, int} or not isfinite(value) or value < 0):
            raise ValueError("El consumo diario debe ser finito y no negativo")


def simulate(case):
    """Usable stock is gross of reservations. Inbound only affects position."""
    result = {"schema_version": "1.0", "kind": "scenario", "scenario_id": case.scenario_id}
    missing = [name for name in (
        "demand", "usable_stock_doses", "committed_doses", "capacity_doses",
    ) if getattr(case, name) is None]
    if case.demand_unit != "doses":
        result["session"] = {"status": "unavailable", "reason": "incompatible_demand_unit"}
    elif missing:
        result["session"] = {"status": "unavailable", "missing": missing}
    else:
        stock = max(0, case.usable_stock_doses - case.committed_doses)
        constraints = {"demand": case.demand, "stock": stock, "capacity": case.capacity_doses}
        served = min(constraints.values())
        result["session"] = {
            "status": "available", "unit": "doses", "uncommitted_stock": stock,
            "feasible_doses": served, "unmet_doses": case.demand - served,
            "limiting_factors": [key for key, value in constraints.items() if value == served],
        }

    missing = [name for name in (
        "usable_stock_doses", "confirmed_inbound_doses", "committed_doses",
        "mean_daily_consumption_doses", "lead_time_days", "safety_stock_doses",
    ) if getattr(case, name) is None]
    if missing:
        result["replenishment"] = {"status": "unavailable", "missing": missing}
    else:
        point = case.mean_daily_consumption_doses * case.lead_time_days + case.safety_stock_doses
        position = case.usable_stock_doses + case.confirmed_inbound_doses - case.committed_doses
        result["replenishment"] = {
            "status": "available", "unit": "doses", "reorder_point": point,
            "inventory_position": position, "review_needed": position <= point,
        }
    return result


def compare(cases):
    if not cases or len({case.scenario_id for case in cases}) != len(cases):
        raise ValueError("Indique escenarios con identificadores únicos")
    results = [simulate(case) for case in cases]
    base = results[0]["session"]
    for result in results:
        current = result["session"]
        if current["status"] == base["status"] == "available":
            result["unmet_delta_vs_first"] = current["unmet_doses"] - base["unmet_doses"]
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    args = parser.parse_args()
    try:
        cases = [Scenario(**item) for item in json.loads(args.input.read_text(encoding="utf-8"))]
        print(json.dumps(compare(cases), indent=2, allow_nan=False))
    except (TypeError, ValueError) as error:
        parser.exit(2, f"Escenario inválido: {error}\n")
