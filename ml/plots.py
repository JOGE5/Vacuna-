"""Save observed-versus-predicted and signed residuals from the held-out set."""
from io import StringIO

import matplotlib

matplotlib.use("Agg")
from matplotlib import dates, pyplot as plt  # noqa: E402


MODEL_LABELS = {
    "last_observed": "Último observado",
    "moving_mean": "Media móvil",
    "seasonal_naive": "Ingenuo estacional",
    "same_season_median": "Mediana estacional",
    "recent_season_profile": "Perfil estacional actualizado",
    "rf_calendar": "Bosque con calendario",
    "rf_lags_d6": "Bosque con rezagos · profundidad 6",
    "rf_lags_d12": "Bosque con rezagos · profundidad 12",
    "hist_gradient_mae": "Boosting con pérdida absoluta",
}


def write_plot(rows, model, horizon, path):
    test = rows.loc[rows.phase.eq("test")]
    predicted = test[model].where(test.common_sample)
    seasonal = test.seasonal_naive.where(test.common_sample)
    x = test.index.to_timestamp()
    with plt.rc_context({"svg.hashsalt": "vacunaplus"}):
        figure, axes = plt.subplots(
            2, 1, figsize=(10, 5.6), sharex=True, layout="constrained",
        )
        observed, residual = axes
        observed.plot(x, test.actual, color="#183344", label="Observado", linewidth=1.4)
        observed.plot(x, predicted, color="#167357", label=MODEL_LABELS[model], linewidth=1.3)
        residual.plot(x, predicted - test.actual, color="#167357", linewidth=1.2)
        if model != "seasonal_naive":
            observed.plot(
                x, seasonal, color="#a44821", linestyle="--", label="Ingenuo estacional",
            )
            residual.plot(x, seasonal - test.actual, color="#a44821", alpha=0.75, linestyle="--")
        period = "día" if test.index.freqstr == "D" else "mes"
        unit = period if horizon == 1 else {"día": "días", "mes": "meses"}[period]
        observed.set(title=f"Evaluación histórica a {horizon} {unit}", ylabel="Dosis")
        handles, labels = observed.get_legend_handles_labels()
        figure.legend(handles, labels, loc="outside upper center", ncols=3, frameon=False)
        residual.axhline(0, color="#465463", linewidth=0.8)
        residual.set(ylabel="Predicción − observado", xlabel="Periodo objetivo")
        locator = dates.AutoDateLocator(minticks=4, maxticks=8)
        residual.xaxis.set_major_locator(locator)
        residual.xaxis.set_major_formatter(dates.ConciseDateFormatter(locator))
        for ax in axes:
            ax.grid(axis="y", alpha=0.2)
            ax.spines[["top", "right"]].set_visible(False)
        svg = StringIO()
        figure.savefig(svg, metadata={"Date": None}, format="svg")
        path.write_text("\n".join(line.rstrip() for line in svg.getvalue().splitlines()) + "\n",
                        encoding="utf-8")
        plt.close(figure)
