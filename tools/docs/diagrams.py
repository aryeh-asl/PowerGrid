"""Schematic diagrams of the Simscape model for the thesis document.

python3 tools/docs/diagrams.py <out_dir>
  fig_bus_wiring.png   blocks of one substation and how they are connected
  fig_run_cycle.png    what happens when the model is run
Drawn from the rules in simscape/build_ee_grid_model.m (names, ports, colours);
they are schematics, not screenshots.
"""
import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch

out = sys.argv[1] if len(sys.argv) > 1 else "."
COL = {"src": "#7fd07f", "load": "#ffb347", "trafo": "#fff176", "line": "#a8d8ff",
       "brk": "#ff80ff", "sens": "#80ffff", "gnd": "#e0e0e0", "sl": "#ffffff", "conv": "#d7c4f0"}


def box(ax, x, y, w, h, name, sub, kind):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.08",
                                fc=COL[kind], ec="black", lw=1.4))
    ax.text(x + w / 2, y + h / 2 + (0.12 if sub else 0), name, ha="center", va="center",
            fontsize=8.5, weight="bold")
    if sub:
        ax.text(x + w / 2, y + h / 2 - 0.2, sub, ha="center", va="center", fontsize=6.8, color="#333")
    return (x, y, w, h)


def wire(ax, pts, kind):
    xs, ys = zip(*pts)
    if kind == "phys":
        ax.plot(xs, ys, color="#1a237e", lw=2.6, solid_capstyle="round", zorder=0)
    elif kind == "ps":
        ax.plot(xs, ys, color="#8d4e00", lw=1.6, ls=(0, (4, 2)), zorder=0)
    else:
        ax.plot(xs[:-1] + (xs[-1],), ys, color="black", lw=1.1, zorder=0)
        ax.add_patch(FancyArrowPatch(pts[-2], pts[-1], arrowstyle="-|>", mutation_scale=11,
                                     color="black", lw=1.1))


def bus_wiring():
    fig, ax = plt.subplots(figsize=(11, 7.2))
    ax.set_xlim(0, 15.5); ax.set_ylim(0, 10); ax.axis("off")
    # bus node
    ax.plot([5.2, 5.2], [1.6, 8.6], color="#1a237e", lw=7, solid_capstyle="butt")
    ax.text(5.45, 1.0, "HAD161 bus node\n(no block: the joined '~' ports)", ha="left", fontsize=8.5,
            color="#1a237e", weight="bold")
    # source and load
    box(ax, 1.0, 6.6, 2.0, 1.1, "Src_HAD161", "Voltage Source (3-ph)", "src")
    box(ax, 1.0, 4.5, 2.0, 1.1, "Load_HAD161", "Wye-Connected Load", "load")
    box(ax, 1.4, 2.6, 1.2, 0.7, "GND_1", "El. Reference", "gnd")
    box(ax, 3.3, 2.6, 1.2, 0.7, "GND_2", "El. Reference", "gnd")
    wire(ax, [(3.0, 7.15), (5.2, 7.15)], "phys"); ax.text(3.1, 7.25, "~", fontsize=9)
    wire(ax, [(3.0, 5.05), (5.2, 5.05)], "phys"); ax.text(3.1, 5.15, "~", fontsize=9)
    wire(ax, [(1.0, 6.9), (0.6, 6.9), (0.6, 2.95), (1.4, 2.95)], "phys"); ax.text(0.65, 6.95, "n", fontsize=9)
    wire(ax, [(2.0, 4.5), (2.0, 4.0), (3.9, 4.0), (3.9, 3.3)], "phys"); ax.text(2.05, 4.1, "n", fontsize=9)
    # transformer to the 400 kV bus
    box(ax, 6.2, 8.0, 2.2, 1.1, "T-HAD400", "Two-Winding Transformer", "trafo")
    wire(ax, [(5.2, 8.55), (6.2, 8.55)], "phys"); ax.text(5.6, 8.65, "~2", fontsize=8)
    wire(ax, [(8.4, 8.55), (9.4, 8.55)], "phys"); ax.text(8.5, 8.65, "~1", fontsize=8)
    ax.text(9.5, 8.55, "to HAD400 node", va="center", fontsize=8.5, color="#1a237e")
    # line with breaker
    box(ax, 6.3, 4.6, 1.6, 1.0, "..._CB", "Circuit Breaker", "brk")
    box(ax, 8.6, 4.6, 2.2, 1.0, "HAD161-NETANYA", "Transmission Line", "line")
    box(ax, 9.1, 3.0, 1.2, 0.7, "GND_...", "El. Reference", "gnd")
    wire(ax, [(5.2, 5.1), (6.3, 5.1)], "phys"); ax.text(5.9, 5.2, "~1", fontsize=8)
    wire(ax, [(7.9, 5.1), (8.6, 5.1)], "phys"); ax.text(7.95, 5.2, "~2", fontsize=8)
    wire(ax, [(10.8, 5.1), (11.8, 5.1)], "phys")
    ax.text(11.9, 5.1, "to NETANYA node", va="center", fontsize=8.5, color="#1a237e")
    wire(ax, [(9.3, 4.6), (9.3, 3.7)], "phys"); wire(ax, [(10.1, 4.6), (10.1, 3.7)], "phys")
    ax.text(9.0, 4.2, "g1", fontsize=8); ax.text(10.15, 4.2, "g2", fontsize=8)
    box(ax, 5.6, 2.2, 1.4, 0.8, "..._trip", "Step (t = trip_s)", "sl")
    box(ax, 7.3, 2.2, 1.2, 0.8, "..._S2PS", "Simulink-PS", "conv")
    wire(ax, [(7.0, 2.6), (7.3, 2.6)], "sig")
    wire(ax, [(8.5, 2.6), (8.75, 2.6), (8.75, 3.8), (7.1, 3.8), (7.1, 4.6)], "ps")
    ax.text(7.15, 4.3, "vT", fontsize=8)
    # measurement chain
    y = 6.8
    box(ax, 5.8, y, 2.2, 0.9, "Vsens_HAD161", "Phase Voltage Sensor", "sens")
    box(ax, 5.8, y - 1.0, 2.2, 0.6, "VsensGnd_HAD161", "", "gnd")
    box(ax, 8.4, y, 1.5, 0.9, "V_HAD161", "PS-Simulink", "conv")
    box(ax, 10.3, y, 1.6, 0.9, "Vpu_HAD161", "Gain -> pu", "sens")
    box(ax, 12.5, y + 0.5, 2.0, 0.8, "Scope_HAD161", "Scope", "sl")
    box(ax, 12.5, y - 0.6, 2.0, 0.8, "ToWs_HAD161", "To Workspace", "sl")
    wire(ax, [(5.2, 7.5), (5.8, 7.5)], "phys"); ax.text(5.35, 7.6, "~1", fontsize=8)
    wire(ax, [(6.9, 6.8), (6.9, 6.4)], "phys")
    wire(ax, [(8.0, 7.25), (8.4, 7.25)], "ps"); ax.text(8.05, 7.35, "V", fontsize=8)
    wire(ax, [(9.9, 7.25), (10.3, 7.25)], "sig")
    wire(ax, [(11.9, 7.25), (12.2, 7.25), (12.2, 7.7), (12.5, 7.7)], "sig")
    wire(ax, [(12.2, 7.25), (12.2, 6.6), (12.5, 6.6)], "sig")
    # solver
    box(ax, 0.6, 0.4, 2.4, 0.8, "Solver Configuration", "one per physical network", "gnd")
    wire(ax, [(3.0, 0.8), (3.9, 0.8), (3.9, 2.6)], "phys")
    # legend
    lx, ly = 11.2, 1.9
    for i, (k, t) in enumerate([("phys", "three-phase physical connection (conserving, ~)"),
                                ("ps", "physical signal (PS)"), ("sig", "Simulink signal")]):
        yy = ly - i * 0.45
        wire(ax, [(lx, yy), (lx + 0.7, yy)], k)
        ax.text(lx + 0.85, yy, t, va="center", fontsize=8)
    ax.set_title("Blocks of one substation in the IsraelGridSimscape model (schematic)", fontsize=11, weight="bold")
    fig.savefig(f"{out}/fig_bus_wiring.png", dpi=170, bbox_inches="tight")


def run_cycle():
    fig, ax = plt.subplots(figsize=(9, 4.6))
    ax.set_xlim(0, 13.6); ax.set_ylim(0, 6.6); ax.axis("off")
    steps = [("Run / sim()", "user, grid_gui,\nrun_ee_grid", "sl"),
             ("InitFcn", "IsraelGrid_params:\ntables -> GP", "conv"),
             ("grid_settings('apply')", "GUI edits, added\nelements, distribution", "conv"),
             ("gp_powerflow", "Newton-Raphson + taps\n-> V, angle, E_src", "src"),
             ("Compile", "Simscape: network\n-> DAE equations", "line"),
             ("Simulate", "ode23t, freq.+time,\nstart from zero", "line"),
             ("Results", "Scopes, V_<bus>,\nplot_ee_map / LV", "sens")]
    w, h, gap = 2.9, 1.9, 0.5
    pos = [(0.2 + k * (w + gap), 4.2) for k in range(4)] + [(0.2 + k * (w + gap), 1.0) for k in range(3)]
    for (t, s, k), (x, y) in zip(steps, pos):
        ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.03,rounding_size=0.15",
                                    fc=COL[k], ec="black", lw=1.3))
        ax.text(x + w / 2, y + 1.35, t, ha="center", va="center", fontsize=10, weight="bold")
        ax.text(x + w / 2, y + 0.6, s, ha="center", va="center", fontsize=9)
    arr = lambda a, b, cs="arc3": ax.add_patch(FancyArrowPatch(a, b, arrowstyle="-|>", mutation_scale=16,
                                                              lw=1.5, connectionstyle=cs))
    for k in range(3):
        x, y = pos[k]; arr((x + w + 0.03, y + h / 2), (x + w + gap - 0.03, y + h / 2))
    x3, y3 = pos[3]
    arr((x3 + w / 2, y3 - 0.03), (pos[4][0] + w / 2, pos[4][1] + h + 0.03), "angle3,angleA=-90,angleB=0")
    for k in range(4, 6):
        x, y = pos[k]; arr((x + w + 0.03, y + h / 2), (x + w + gap - 0.03, y + h / 2))
    ax.text(0.2, 3.55, "every run: parameter changes need no rebuild", fontsize=9.5, style="italic")
    ax.text(0.2, 0.45, "topology changes (bus / branch / source / breaker): Build model again", fontsize=9.5,
            style="italic")
    fig.savefig(f"{out}/fig_run_cycle.png", dpi=170, bbox_inches="tight")


bus_wiring()
run_cycle()
