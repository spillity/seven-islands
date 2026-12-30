"""Engine loops and engine one-shots (start, stop, kick start).

Model: every combustion is an impulse at the firing instant (with jitter,
per-cylinder imbalance and cycle-to-cycle variation).  The impulse train
excites (a) a tonal kernel of damped exhaust resonances, (b) a band-limited
noise burst (the gas 'pop'), (c) for diesels a short metallic knock, then
passes through exhaust-pipe peaks and a muffler low-pass.  Valve-train
ticks, body rattles, CVT/gear/turbo whine and intake hiss are mixed on top.
Loops are rendered on a circular buffer, so they are seamless.

    python3 tools/audio/sfx/gen_engines.py
"""
import numpy as np

import synth as S

SR = 22050

# kf/kd/ka: tonal kernel freqs/decays/amps; n*: exhaust-noise burst;
# knock: diesel clatter; peq: exhaust resonances (Hz, Q, dB); lp: muffler;
# tick: valve-train tick; rattle: body panels; whine: (ratio to crank Hz, amp,
# harmonics); intake: hiss amount.
ENGINES = {
    "scooter": dict(cyl=1, idle=1500, drive=5400, Lidle=1.6, Ldrive=1.2,
                    kf=[120, 340, 900], kd=[0.012, 0.006, 0.003], ka=[1, .5, .2],
                    nlo=300, nhi=3000, nd=0.004, na=0.35, knock=0,
                    peq=[(180, 1.5, 6), (620, 2, 4)], lp=2400, tick=0.03, rattle=0.04,
                    whine=(13.5, 0.06, [1, .4, .15]), intake=0.12, jitter=0.012, ampvar=0.08),
    "bike": dict(cyl=1, idle=1250, drive=4800, Lidle=1.6, Ldrive=1.2,
                 kf=[95, 260, 700, 1500], kd=[0.015, 0.008, 0.004, 0.002], ka=[1, .6, .3, .12],
                 nlo=400, nhi=4000, nd=0.005, na=0.6, knock=0,
                 peq=[(140, 1.5, 6), (430, 2, 5)], lp=3400, tick=0.06, rattle=0.03,
                 whine=(5.2, 0.02, [1, .5]), intake=0.1, jitter=0.012, ampvar=0.1),
    "heavy": dict(cyl=1, idle=780, drive=2600, Lidle=2.1, Ldrive=1.4,
                  kf=[46, 105, 290, 640], kd=[0.055, 0.028, 0.011, 0.004], ka=[1, .75, .3, .1],
                  nlo=180, nhi=1700, nd=0.014, na=0.55, knock=0,
                  peq=[(68, 1.2, 8), (210, 1.8, 4)], lp=1500, tick=0.09, rattle=0.03,
                  whine=None, intake=0.05, jitter=0.035, ampvar=0.25),
    "auto": dict(cyl=1, idle=1150, drive=3300, Lidle=1.6, Ldrive=1.3,
                 kf=[85, 240, 650, 1300], kd=[0.012, 0.006, 0.004, 0.003], ka=[1, .6, .4, .25],
                 nlo=500, nhi=5000, nd=0.006, na=0.8, knock=0.15,
                 peq=[(300, 2, 6), (1200, 3, 7), (2400, 4, 4)], lp=5200, tick=0.08, rattle=0.3,
                 whine=None, intake=0.08, jitter=0.02, ampvar=0.15),
    "taxi": dict(cyl=4, idle=760, drive=2900, Lidle=1.6, Ldrive=1.2,
                 kf=[110, 280, 600], kd=[0.010, 0.006, 0.004], ka=[1, .5, .25],
                 nlo=300, nhi=2500, nd=0.004, na=0.4, knock=0, cylvar=[0, .18, -.12, .09],
                 peq=[(120, 1.5, 5), (480, 2, 3)], lp=2300, tick=0.045, rattle=0.12,
                 whine=(2.0, 0.015, [1]), intake=0.4, jitter=0.02, ampvar=0.1),
    "car": dict(cyl=4, idle=850, drive=3300, Lidle=1.4, Ldrive=1.1,
                kf=[135, 380, 900], kd=[0.008, 0.004, 0.002], ka=[1, .45, .15],
                nlo=300, nhi=2600, nd=0.003, na=0.22, knock=0, cylvar=[0, .04, -.03, .02],
                peq=[(150, 1.5, 4), (700, 2, 2)], lp=2900, tick=0.015, rattle=0.0,
                whine=(3.0, 0.012, [1, .3]), intake=0.15, jitter=0.004, ampvar=0.04),
    "suv": dict(cyl=4, idle=800, drive=2500, Lidle=1.6, Ldrive=1.2,
                kf=[90, 250, 700], kd=[0.012, 0.006, 0.003], ka=[1, .5, .2],
                nlo=250, nhi=2400, nd=0.004, na=0.35, knock=0.65, knf=[2500, 3700, 5200],
                cylvar=[0, .06, -.05, .04],
                peq=[(100, 1.5, 5), (330, 2, 3)], lp=4200, tick=0.02, rattle=0.08,
                whine=(38.0, 0.012, [1]), intake=0.1, jitter=0.008, ampvar=0.06),
    "tempo": dict(cyl=1, idle=950, drive=2700, Lidle=1.7, Ldrive=1.3,
                  kf=[62, 160, 420, 900], kd=[0.03, 0.015, 0.006, 0.003], ka=[1, .7, .35, .15],
                  nlo=250, nhi=3000, nd=0.008, na=0.6, knock=1.0, knf=[2100, 3300, 4600],
                  peq=[(90, 1.5, 6), (260, 2, 4)], lp=4600, tick=0.05, rattle=0.3,
                  whine=None, intake=0.06, jitter=0.02, ampvar=0.12),
    "bus": dict(cyl=6, idle=650, drive=1900, Lidle=1.8, Ldrive=1.3,
                kf=[66, 170, 440], kd=[0.022, 0.01, 0.005], ka=[1, .55, .25],
                nlo=150, nhi=1800, nd=0.006, na=0.35, knock=0.4, knf=[1500, 2400, 3300],
                cylvar=[0, .05, -.04, .03, -.05, .02],
                peq=[(58, 1.2, 6), (140, 1.6, 4)], lp=2400, tick=0.02, rattle=0.15,
                whine=(22.0, 0.015, [1, .3]), intake=0.12, jitter=0.006, ampvar=0.06),
}


def firing_times_loop(rpm, L, cyl, sp, rng):
    cyc_hz = rpm / 120.0
    C = max(2, round(L * cyc_hz))
    n = int(round(C / cyc_hz * SR))
    cyc_hz = C * SR / n
    rpm_real = cyc_hz * 120
    c = np.repeat(np.arange(C), cyl)
    j = np.tile(np.arange(cyl), C)
    t = (c + j / cyl) / cyc_hz
    t = t + rng.standard_normal(len(t)) * sp["jitter"] / (cyc_hz * cyl)
    cv = np.array(sp.get("cylvar", [0] * cyl))
    slow = 1 + 0.12 * np.sin(2 * np.pi * rng.integers(1, 3) * c / C + rng.uniform(0, 6))
    a = (1 + cv[j]) * np.maximum(0.2, 1 + sp["ampvar"] * rng.standard_normal(len(t))) * slow
    return t, a, n, rpm_real


def firing_times_curve(rpm_curve, cyl):
    """rpm_curve: per-sample rpm. Returns firing times for a varying rpm."""
    cycles = np.cumsum(rpm_curve / 120.0) / SR * cyl
    k = np.arange(1, int(cycles[-1]) + 1)
    idx = np.searchsorted(cycles, k)
    return idx / SR


def impulses(times, amps, n, circular):
    imp = np.zeros(n)
    idx = np.round(np.asarray(times) * SR).astype(int)
    if circular:
        idx %= n
        np.add.at(imp, idx, amps)
    else:
        ok = (idx >= 0) & (idx < n)
        np.add.at(imp, idx[ok], np.asarray(amps)[ok])
    return imp


def cv(x, k, circular):
    return S.conv_circ(x, k) if circular else S.conv(x, k)[: len(x)]


def render(times, amps, n, sp, rng, rpm, circular=True, load=0.0):
    """rpm: scalar or per-sample array.  load 0..1 brightens the sound."""
    rpm_arr = np.broadcast_to(np.asarray(rpm, float), (n,)).copy()
    imp = impulses(times, amps, n, circular)
    klen = int(0.3 * SR)
    kern = S.modal(klen, SR, sp["kf"], sp["kd"], sp["ka"], None, phase_rand=False)
    # a sharp pressure step at the very start of each pop
    kern[:40] += np.hanning(80)[:40] * 0.0 + np.exp(-np.arange(40) / 6.0) * 0.6
    tone = cv(imp, kern, circular)
    envk = S.env_exp(klen, SR, sp["nd"] * (1 + 0.5 * load), 0.0004)
    nenv = cv(np.abs(imp), envk, circular)
    nz = S.white(n, rng) * nenv
    nz = S.bp(nz, sp["nlo"], min(sp["nhi"] * (1 + 0.6 * load), SR * 0.45), SR, 2, circular)
    body = tone + nz * sp["na"] * (1 + 0.6 * load) * 3.0
    if sp["knock"]:
        kk = S.env_exp(int(0.03 * SR), SR, 0.0025, 0.0002)
        kenv = cv(np.abs(imp), kk, circular)
        knz = S.hp(S.white(n, rng), 1200, SR, 2, circular) * kenv
        ring = sum(S.reson(knz, f, 12, SR, circular) for f in sp.get("knf", [2600, 3900, 5400]))
        body += (knz * 0.6 + ring * 2.5) * sp["knock"] * 2.0
    for f, q, g in sp["peq"]:
        body = S.peq(body, f, q, g, SR, circular)
    body = S.lp(body, sp["lp"] * (1 + 0.4 * load), SR, 2, circular)
    body = body / (np.std(body) + 1e-9)
    out = body
    # valve-train ticks: offset half way between firings, crisp and small
    if sp["tick"]:
        tt = np.asarray(times) + 0.5 / (np.mean(rpm_arr) / 120 * sp["cyl"])
        timp = impulses(tt, np.ones(len(tt)) * (0.7 + 0.3 * rng.random(len(tt))), n, circular)
        tk = S.modal(int(0.02 * SR), SR, [3100, 4700, 6900], [0.002, 0.0015, 0.001], [1, .7, .4], rng)
        out = out + cv(timp, tk, circular) * sp["tick"] * 6
    if sp["rattle"]:
        m = rng.random(len(times)) < 0.65
        rt = np.asarray(times)[m] + rng.uniform(0.002, 0.02, m.sum())
        ra = rng.uniform(0.3, 1.0, m.sum())
        rimp = impulses(rt, ra, n, circular)
        rk = S.modal(int(0.08 * SR), SR, [820, 1430, 2210, 3170, 4380],
                     [0.02, 0.015, 0.012, 0.008, 0.006], [1, .8, .7, .5, .3], rng)
        rk += S.white(len(rk), rng) * S.env_exp(len(rk), SR, 0.003) * 0.5
        out = out + cv(rimp, rk, circular) * sp["rattle"] * 3
    if sp["whine"]:
        ratio, wa, harm = sp["whine"]
        wf = ratio * rpm_arr / 60.0
        wobble = 1 + 0.004 * S.smooth_rand(n, SR, 3, rng, periodic=circular)
        w = S.harmonic_osc(wf * wobble, SR, harm, loop=circular)
        out = out + w * wa * (1 + 2 * load) * 4
    if sp["intake"]:
        firing_hz = rpm_arr / 120 * sp["cyl"]
        ph = S.phase_from_freq(firing_hz, SR, loop=circular)
        am = 0.6 + 0.4 * np.sin(ph + 1.0)
        hs = S.bp(S.white(n, rng), 700, 3800, SR, 2, circular) * am
        out = out + hs * sp["intake"] * (1 + load)
    # a little low mechanical rumble that follows the engine
    rum = S.lp(S.white(n, rng), 120, SR, 2, circular)
    out = out + rum / (np.std(rum) + 1e-9) * 0.15
    # phone-speaker friendly tilt: tame sub-bass, lift the 0.4-2 kHz bark
    out = S.hp(out, 38, SR, 2, circular)
    out = S.peq(out, 65, 0.8, -7, SR, circular)
    out = S.peq(out, 900, 0.6, 6, SR, circular)
    return out


def engine_loop(name, kind, rng):
    sp = ENGINES[name]
    rpm = sp[kind]
    L = sp["Lidle" if kind == "idle" else "Ldrive"]
    t, a, n, rpm_real = firing_times_loop(rpm, L, sp["cyl"], sp, rng)
    load = 0.0 if kind == "idle" else 1.0
    y = render(t, a, n, sp, rng, rpm_real, True, load)
    return y, rpm_real


def engine_oneshot(name, rpm_curve, gate, rng, load=0.3):
    sp = ENGINES[name]
    n = len(rpm_curve)
    t = firing_times_curve(rpm_curve, sp["cyl"])
    gi = np.clip((t * SR).astype(int), 0, n - 1)
    a = gate[gi] * np.maximum(0.2, 1 + sp["ampvar"] * rng.standard_normal(len(t)))
    keep = a > 0.01
    return render(t[keep], a[keep], n, sp, rng, rpm_curve, False, load)


def starter_motor(n, sr, rng, crank_hz=4.5, motor_hz=180):
    """Geared starter: whining motor whose speed dips on each compression."""
    t = S.secs(n, sr)
    comp = 0.5 + 0.5 * np.sin(2 * np.pi * crank_hz * t) ** 2
    f = motor_hz * (0.75 + 0.25 * comp) * np.minimum(1, 0.5 + t * 4)
    w = S.harmonic_osc(f, sr, [1, .6, .5, .3, .25, .2, .1])
    w = S.softclip(w, 2)
    gear = S.bp(S.white(n, rng), 1500, 5000, sr) * (0.4 + 0.6 * comp)
    return S.lp(w, 3000, sr) * 0.6 + gear * 0.15


def main():
    rng = np.random.default_rng(350)
    info = {}
    for name in ENGINES:
        for kind in ("idle", "drive"):
            y, rpm = engine_loop(name, kind, rng)
            tgt = -17 if kind == "idle" else -14
            S.save(S.SFX_DIR, f"engine_{name}_{kind}", y, SR, tgt, -3, loop=True)
            info[f"{name}_{kind}"] = rpm
    for k, v in info.items():
        print(f"  base rpm {k:14s} {v:7.0f}")

    # ---- car starter crank -> catch -> settle at idle
    n = int(2.6 * SR)
    t = S.secs(n, SR)
    st = starter_motor(n, SR, rng) * np.where(t < 0.95, 1, np.exp(-(t - 0.95) / 0.04))
    rpm = np.where(t < 0.9, 260, 0) + np.where(t >= 0.9, 850 + 1100 * np.exp(-(t - 1.05) ** 2 / 0.05) * (t > 0.9), 0)
    rpm = np.maximum(rpm, 200)
    gate = np.where(t < 0.85, 0.0, 1.0) * np.minimum(1, (t - 0.85).clip(0) * 20)
    eng = engine_oneshot("car", rpm, gate, rng, 0.5)
    comp = S.bp(S.white(n, rng), 200, 900, SR) * (0.5 + 0.5 * np.sin(2 * np.pi * 4.5 * t) ** 8) * (t < 0.95)
    y = st * 0.8 + eng / np.max(np.abs(eng)) * 0.9 + comp * 0.1
    y *= np.where(t > 2.3, np.exp(-(t - 2.3) / 0.12), 1)
    S.save(S.SFX_DIR, "engine_start_car", y, SR, -14)

    # ---- bike electric start: short crank, catches, blip
    n = int(1.9 * SR)
    t = S.secs(n, SR)
    st = starter_motor(n, SR, rng, crank_hz=7, motor_hz=240) * np.where(t < 0.5, 1, np.exp(-(t - 0.5) / 0.03))
    rpm = np.where(t < 0.45, 350, 1250 + 2600 * np.exp(-(t - 0.75) ** 2 / 0.02))
    gate = (t > 0.42).astype(float)
    eng = engine_oneshot("bike", rpm, gate, rng, 0.6)
    y = st * 0.7 + eng / np.max(np.abs(eng))
    y *= np.where(t > 1.6, np.exp(-(t - 1.6) / 0.1), 1)
    S.save(S.SFX_DIR, "engine_start_bike", y, SR, -14)

    # ---- kick start: lever clack + ratchet sweep, two kicks, second one catches
    n = int(2.8 * SR)
    t = S.secs(n, SR)
    y = np.zeros(n)
    for k0 in (0.05, 1.0):
        clack = S.modal(int(0.15 * SR), SR, [380, 1250, 2650, 4100], [0.04, 0.02, 0.01, 0.006], [1, .8, .6, .3], rng)
        S.place(y, clack * 0.8, k0 * SR)
        # ratchet: fast clicks while lever travels
        rt = k0 + 0.03 + np.cumsum(np.full(9, 0.018) * np.linspace(1, 1.6, 9))
        for r in rt:
            c = S.modal(int(0.02 * SR), SR, [2900, 5100], [0.003, 0.002], [1, .6], rng)
            S.place(y, c * 0.25, r * SR)
        # crank turning over: dull compression thumps
        for i in range(3):
            th = S.modal(int(0.12 * SR), SR, [70, 160], [0.03, 0.015], [1, .5], rng)
            S.place(y, th * 0.5 * (1 - i * 0.25), (k0 + 0.08 + i * 0.09) * SR)
        bottom = S.modal(int(0.2 * SR), SR, [520, 1800, 3300], [0.05, 0.02, 0.01], [1, .6, .4], rng)
        S.place(y, bottom * 0.6, (k0 + 0.3) * SR)
    rpm = np.where(t < 1.15, 300, 1250 + 2200 * np.exp(-(t - 1.5) ** 2 / 0.03))
    gate = (t > 1.12).astype(float)
    eng = engine_oneshot("bike", rpm, gate, rng, 0.5)
    y = y + eng / np.max(np.abs(eng)) * 0.9
    y *= np.where(t > 2.5, np.exp(-(t - 2.5) / 0.1), 1)
    S.save(S.SFX_DIR, "kick_start", y, SR, -14)

    # ---- engine stop: idle runs down with a final shudder
    n = int(1.6 * SR)
    t = S.secs(n, SR)
    rpm = np.maximum(80, 850 * np.exp(-t / 0.35))
    gate = np.clip(1 - t / 0.9, 0, 1) ** 0.7
    eng = engine_oneshot("car", rpm, gate, rng, 0.0)
    shud = S.modal(int(0.4 * SR), SR, [42, 95, 210], [0.1, 0.05, 0.03], [1, .6, .3], rng)
    y = eng / np.max(np.abs(eng))
    S.place(y, shud * 0.8, 0.75 * SR)
    tick = S.modal(int(0.03 * SR), SR, [3800, 6100], [0.004, 0.002], [1, .5], rng)
    S.place(y, tick * 0.15, 1.25 * SR)
    S.save(S.SFX_DIR, "engine_stop", y, SR, -15)


if __name__ == "__main__":
    main()
