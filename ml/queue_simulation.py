"""Single-session, deterministic discrete-event queue for explicit arrival schedules."""
from heapq import heapreplace
from statistics import fmean

from .logistics import require_counts


def simulate_queue(arrivals, *, workers, service_slots, closes_at, stock):
    """One administrative service and one allocated dose per synthetic arrival."""
    require_counts((*arrivals, workers, service_slots, closes_at, stock))
    if min(workers, service_slots, closes_at) < 1:
        raise ValueError("Se requieren capacidad temporal y puestos positivos")
    next_free = [0] * workers
    waits = []
    missed_capacity = missed_stock = 0
    for arrives in sorted(arrivals):
        starts = max(arrives, next_free[0])
        ends = starts + service_slots
        if ends > closes_at:
            missed_capacity += 1
        elif stock == 0:
            missed_stock += 1
        else:
            heapreplace(next_free, ends)
            waits.append(starts - arrives)
            stock -= 1
    return {
        "arrivals": len(arrivals), "served": len(waits), "unmet_capacity": missed_capacity,
        "unmet_stock": missed_stock, "usable_ending": stock,
        "mean_wait_slots": fmean(waits) if waits else None,
        "max_wait_slots": max(waits, default=None),
    }
