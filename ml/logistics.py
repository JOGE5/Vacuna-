"""Small multi-period stock allocation study using SciPy HiGHS and a dose replay."""
from dataclasses import dataclass
from math import floor, isfinite

import numpy as np
from scipy.optimize import linprog


def require_counts(values):
    if any(type(value) is not int or value < 0 for value in values):
        raise ValueError("Cantidades y periodos deben ser enteros no negativos")


@dataclass(frozen=True)
class Lot:
    key: str
    arrival: int
    expires: int
    quantity: int
    optional: bool = False


@dataclass(frozen=True)
class Costs:
    currency: str
    source: str
    shortage: float
    expiry: float
    additional: float

    def __post_init__(self):
        if not self.currency or not self.source or not all(
            type(cost) in (int, float) and isfinite(cost) and cost >= 0 for cost in (self.shortage, self.expiry, self.additional)
        ):
            raise ValueError("Los costos requieren fuente, moneda y valores explícitos no negativos")

    def total(self, shortage, expiry, additional):
        return self.shortage * shortage + self.expiry * expiry + self.additional * additional


@dataclass(frozen=True)
class Study:
    capacity: tuple[int, ...]
    lots: tuple[Lot, ...]
    demands: dict[str, tuple[int, ...]]
    nominal: str
    supply_limit: int
    costs: Costs | None = None

    def __post_init__(self):
        if not self.capacity or not self.lots or self.nominal not in self.demands:
            raise ValueError("Falta capacidad, inventario o escenario nominal")
        require_counts((*self.capacity, self.supply_limit))
        names = [lot.key for lot in self.lots]
        if not all(names) or len(set(names)) != len(names):
            raise ValueError("Identificadores de lotes repetidos o vacíos")
        for lot in self.lots:
            require_counts((lot.arrival, lot.expires, lot.quantity))
            if lot.arrival > lot.expires or lot.arrival >= len(self.capacity):
                raise ValueError("Vigencia de lote fuera del estudio")
        for demand in self.demands.values():
            require_counts(demand)
            if len(demand) != len(self.capacity):
                raise ValueError("Longitudes distintas para demanda y capacidad")


class AllocationProblem:
    """Construct a common receipt plan and scenario-specific service upper bounds."""

    def __init__(self, study, robust):
        self.study = study
        self.robust = robust
        names = tuple(study.demands) if robust else (study.nominal,)
        self.orders = {lot.key: i for i, lot in enumerate(l for l in study.lots if l.optional)}
        self.assignments = {}
        index = len(self.orders)
        for name in names:
            for lot in study.lots:
                for day in range(lot.arrival, min(lot.expires + 1, len(study.capacity))):
                    self.assignments[name, lot.key, day] = index
                    index += 1
        self.peak = index if robust else None
        self.size = index + int(robust)
        self.rows, self.bounds = [], []
        self.expired = {lot.key for lot in study.lots if lot.expires < len(study.capacity)}
        self.receipts = self.vector()
        self.receipts[list(self.orders.values())] = 1
        self.cap_bounds = [(0, None)] * self.size
        for lot in study.lots:
            if lot.optional:
                self.cap_bounds[self.orders[lot.key]] = (0, lot.quantity)
        self.add(self.receipts, study.supply_limit)
        for name in names:
            self.constrain_case(name)
        self.criteria = self.objectives(names)

    def vector(self):
        return np.zeros(self.size)

    def add(self, row, limit):
        self.rows.append(row)
        self.bounds.append(limit)

    def constrain_case(self, name):
        for day, capacity in enumerate(self.study.capacity):
            row = self.vector()
            for lot in self.study.lots:
                index = self.assignments.get((name, lot.key, day))
                if index is not None:
                    row[index] = 1
            self.add(row, min(capacity, self.study.demands[name][day]))
        for lot in self.study.lots:
            row = self.vector()
            for day in range(len(self.study.capacity)):
                index = self.assignments.get((name, lot.key, day))
                if index is not None:
                    row[index] = 1
            if lot.optional:
                row[self.orders[lot.key]] = -1
            self.add(row, 0 if lot.optional else lot.quantity)

    def objectives(self, names):
        total_losses, total_expiry = self.vector(), self.vector()
        expiry_base = sum(lot.quantity for lot in self.study.lots if lot.key in self.expired and not lot.optional)
        for name in names:
            unmet, expiry = self.vector(), self.vector()
            for (case, lot, _), index in self.assignments.items():
                if case == name:
                    unmet[index] = -1
                    if lot in self.expired:
                        expiry[index] = -1
            for lot in self.expired.intersection(self.orders):
                expiry[self.orders[lot]] = 1
            costs = self.study.costs
            constant = sum(self.study.demands[name])
            loss = unmet
            if costs is not None:
                loss = costs.shortage * unmet + costs.expiry * expiry + costs.additional * self.receipts
                constant = costs.shortage * constant + costs.expiry * expiry_base
            total_losses += loss
            total_expiry += expiry
            if self.robust:
                worst = loss.copy()
                worst[self.peak] = -1
                self.add(worst, -constant)
        if not self.robust:
            return [total_losses, total_expiry, self.receipts]
        worst = self.vector()
        worst[self.peak] = 1
        return [worst, total_losses, total_expiry, self.receipts]

    def solve(self):
        solution = None
        for criterion in self.criteria:
            optimum = linprog(criterion, A_ub=self.rows, b_ub=self.bounds,
                              bounds=self.cap_bounds, method="highs")
            if not optimum.success:
                raise ValueError(f"No se pudo resolver la asignación: {optimum.message}")
            self.add(criterion, optimum.fun + 1e-7)
            solution = optimum.x
        return {lot: float(solution[i]) for lot, i in self.orders.items()}


def replay(study, orders):
    """Evaluate a fixed integer plan under realized daily demand using FEFO."""
    optional = {lot.key: lot for lot in study.lots if lot.optional}
    if set(orders) != set(optional):
        raise ValueError("El plan debe especificar todos los lotes opcionales")
    require_counts(orders.values())
    additional = sum(orders.values())
    if additional > study.supply_limit or any(q > optional[key].quantity for key, q in orders.items()):
        raise ValueError("El plan excede los límites de abastecimiento")
    ordered = sorted(study.lots, key=lambda lot: (lot.expires, lot.key))
    results = {}
    for name, demand in study.demands.items():
        stock = {lot.key: orders[lot.key] if lot.optional else lot.quantity for lot in ordered}
        supplied = 0
        for day, requested in enumerate(demand):
            remaining = min(requested, study.capacity[day])
            for lot in ordered:
                if lot.arrival <= day <= lot.expires:
                    count = min(stock[lot.key], remaining)
                    stock[lot.key] -= count
                    supplied += count
                    remaining -= count
        expired = sum(stock[lot.key] for lot in ordered if lot.expires < len(demand))
        unmet = sum(demand) - supplied
        results[name] = {
            "served": supplied, "unmet": unmet, "expired": expired,
            "usable_ending": sum(stock.values()) - expired,
        }
        if study.costs is not None:
            results[name]["cost"] = study.costs.total(unmet, expired, additional)
    return results


def integer_quantity(quantity):
    nearest = round(quantity)
    if abs(quantity - nearest) <= 1e-6:
        return max(0, nearest)
    return max(0, floor(quantity))


def compare_plans(study):
    reports = {}
    for name in ("nominal", "robust"):
        fractional = AllocationProblem(study, robust=name == "robust").solve()
        doses = {key: integer_quantity(qty) for key, qty in fractional.items()}
        scenarios = replay(study, doses)
        reports[name] = {
            "lp_receipts": {key: round(qty, 6) for key, qty in fractional.items()},
            "integer_receipts": doses, "additional": sum(doses.values()),
            "worst_unmet": max(result["unmet"] for result in scenarios.values()),
            "scenarios": scenarios,
        }
    return {
        "currency": study.costs.currency if study.costs else None,
        "cost_source": study.costs.source if study.costs else None,
        "plans": reports,
    }
