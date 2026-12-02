"""Report figures from the KneeIdentification --export output.

Usage (from KneeJointModel/):
    KneeIdentification/KneeIdentification --export "passsive2 (1).DAT" report/data
    python3 report/plot_figures.py report/data report/figures
"""
import csv
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402

# Validated categorical order (dataviz reference palette, light mode).
# Green and amber are below 3:1 contrast, so every chart that uses them also
# has a legend and a distinct line style.
SERIES = ["#2a78d6", "#eb6834", "#1baf7a", "#eda100"]
INK, INK2, MUTED, GRID, AXIS = "#0b0b0b", "#52514e", "#898781", "#e1e0d9", "#c3c2b7"
STYLES = ["-", "--", "-.", ":"]

plt.rcParams.update({
    "font.family": "serif", "font.serif": ["Times New Roman", "DejaVu Serif"],
    "figure.facecolor": "white", "axes.facecolor": "white",
    "axes.edgecolor": AXIS, "axes.labelcolor": INK2, "axes.titlecolor": INK,
    "axes.titlesize": 11, "axes.titleweight": "bold", "axes.labelsize": 10,
    "xtick.color": INK2, "ytick.color": INK2, "xtick.labelsize": 9, "ytick.labelsize": 9,
    "axes.grid": True, "grid.color": GRID, "grid.linewidth": 0.6,
    "axes.spines.top": False, "axes.spines.right": False,
    "lines.linewidth": 1.6, "legend.frameon": False, "legend.fontsize": 9,
    "savefig.dpi": 200, "savefig.bbox": "tight",
})


def load(path):
    with Path(path).open() as f:
        rd = csv.reader(f)
        header = next(rd)
        rows = [r for r in rd if r]
    cols = {}
    for i, h in enumerate(header):
        vals = []
        for r in rows:
            try:
                vals.append(float(r[i]))
            except ValueError:
                vals.append(r[i])
        cols[h] = np.array(vals, dtype=object if any(isinstance(v, str) for v in vals) else float)
    return cols


def save(fig, out, name):
    fig.savefig(out / name)
    plt.close(fig)
    print("wrote", name)


def fig_recording(d, out):
    rec, tr = load(d / "recording.csv"), load(d / "trials.csv")
    fig, ax = plt.subplots(figsize=(7.0, 2.8))
    for i, (a, b) in enumerate(zip(tr["start_s"], tr["end_s"])):
        ax.axvspan(a, b, color=SERIES[0], alpha=0.10, lw=0)
        ax.text((a + b) / 2, 118, f"Trial {i + 1}", ha="center", fontsize=9, color=INK2)
    ax.plot(rec["t"], rec["knee_deg"], color=INK, lw=1.0)
    ax.set_xlabel("Time (s)")
    ax.set_ylabel("Knee angle (deg)")
    ax.set_ylim(-5, 125)
    save(fig, out, "fig_recording.png")


def fig_sensitivity(d, out):
    s = load(d / "sensitivity.csv")
    fig, axes = plt.subplots(2, 1, figsize=(7.0, 4.4), sharex=True,
                             gridspec_kw={"height_ratios": [1, 1.4]})
    axes[0].plot(s["t"], s["model_knee_deg"], color=INK, lw=1.2)
    axes[0].set_ylabel("Model knee\nangle (deg)")
    for i, (key, name) in enumerate([("s_c", "c"), ("s_k1", "k1"), ("s_k2", "k2")]):
        axes[1].plot(s["t"], s[key], color=SERIES[i], ls=STYLES[i],
                     label=r"$\partial\theta/\partial " + name.replace("k", "k_") + "$")
    axes[1].set_ylabel("Sensitivity\n(rad per unit)")
    axes[1].set_xlabel("Time (s)")
    axes[1].legend(ncol=3, loc="upper right")
    save(fig, out, "fig_sensitivity.png")


def fig_stepsize(d, out):
    st = load(d / "stepsize.csv")
    fig, ax = plt.subplots(figsize=(5.0, 3.0))
    ok = st["stable"] > 0.5
    ax.loglog(st["h"][ok], st["max_err_deg"][ok], "o-", color=SERIES[0], ms=5,
              label="RK4")
    for h in st["h"][~ok]:
        ax.axvline(h, color=SERIES[1], ls="--", lw=1.2, label=f"h = {h:g} s: unstable")
    ax.axvline(0.001, color=MUTED, ls=":", lw=1.0)
    ax.annotate("h used (0.001 s)", (0.001, 1e-3), xytext=(4, 0), textcoords="offset points",
                fontsize=8, color=INK2)
    ax.set_xlabel("Step h (s)")
    ax.set_ylabel("Max error over 10 s (deg)")
    ax.legend(loc="lower right")
    save(fig, out, "fig_stepsize.png")


def fig_recovery(d, out):
    h = load(d / "recovery_history.csv")
    truth = {"c": 0.2, "k1": 2.0, "k2": 1.0}
    fig, axes = plt.subplots(1, 2, figsize=(7.2, 2.9))
    axes[0].semilogy(h["k"], h["J"], color=SERIES[0])
    axes[0].set_xlabel("Iteration")
    axes[0].set_ylabel("J (rad$^2$)")
    axes[0].set_title("Objective", fontsize=10)
    for i, p in enumerate(["c", "k1", "k2"]):
        axes[1].plot(h["k"], h[p] / truth[p], color=SERIES[i], ls=STYLES[i], label=p)
    axes[1].axhline(1, color=MUTED, lw=0.8)
    axes[1].set_xlabel("Iteration")
    axes[1].set_ylabel("Estimate / true value")
    axes[1].set_title("Parameters", fontsize=10)
    axes[1].legend()
    fig.tight_layout()
    save(fig, out, "fig_recovery.png")


def fit_panel(ax, f, title, show_initial=True):
    ax.plot(f["t"], f["measured_deg"], color=INK, lw=1.3, label="Measured")
    if show_initial:
        ax.plot(f["t"], f["initial_deg"], color=MUTED, ls=":", lw=1.2, label="Initial guess")
    ax.plot(f["t"], f["final_deg"], color=SERIES[0], ls="--", lw=1.5, label="Identified model")
    ax.set_title(title, fontsize=10)
    ax.set_ylabel("Knee angle (deg)")


def fig_fit_real(d, out):
    fig, axes = plt.subplots(3, 1, figsize=(7.0, 7.2), sharex=True)
    s = load(d / "real_summary.csv")
    for t in range(3):
        f = load(d / f"fit_trial{t + 1}.csv")
        fit_panel(axes[t], f, f"Trial {t + 1}  (RMS = {s['RMS_deg'][t]:.2f} deg)")
    axes[0].legend(ncol=3, loc="lower right")
    axes[-1].set_xlabel("Time from the 15 deg crossing (s)")
    fig.tight_layout()
    save(fig, out, "fig_fit_real.png")


def fig_history_real(d, out):
    fig, ax = plt.subplots(figsize=(7.0, 2.6))
    for t in range(3):
        h = load(d / f"history_trial{t + 1}.csv")
        ax.plot(h["k"], h["RMS_deg"], color=SERIES[t], ls=STYLES[t], label=f"Trial {t + 1}")
    ax.set_xlabel("Iteration")
    ax.set_ylabel("RMS error (deg)")
    ax.legend()
    save(fig, out, "fig_history_real.png")


def fig_fit_hold(d, out):
    """Old rule for comparison: start at the hold point from rest."""
    fig, axes = plt.subplots(3, 1, figsize=(7.0, 7.2), sharex=True)
    s = load(d / "hold_summary.csv")
    for t in range(3):
        f = load(d / f"fit_hold_trial{t + 1}.csv")
        fit_panel(axes[t], f, f"Trial {t + 1}, hold-point start  (RMS = {s['RMS_deg'][t]:.2f} deg)")
    axes[0].legend(ncol=3, loc="lower right")
    axes[-1].set_xlabel("Time from hold point (s)")
    fig.tight_layout()
    save(fig, out, "fig_fit_hold.png")


def fig_release(d, out):
    """First 0.8 s of trial 1: measured vs the identified parameters released
    from rest at the hold point."""
    f = load(d / "release_trial1.csv")
    m = f["t"] <= 0.8
    fig, ax = plt.subplots(figsize=(5.0, 2.9))
    ax.plot(f["t"][m], f["measured_deg"][m], "o-", color=INK, ms=4, lw=1.2, label="Measured")
    ax.plot(f["t"][m], f["final_deg"][m], "s--", color=SERIES[0], ms=4,
            label="Model released from rest")
    ax.set_xlabel("Time from hold point (s)")
    ax.set_ylabel("Knee angle (deg)")
    ax.legend(loc="upper left")
    save(fig, out, "fig_release.png")


def main():
    d, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    fig_recording(d, out)
    fig_sensitivity(d, out)
    fig_stepsize(d, out)
    fig_recovery(d, out)
    fig_fit_real(d, out)
    fig_history_real(d, out)
    fig_fit_hold(d, out)
    fig_release(d, out)


if __name__ == "__main__":
    main()
