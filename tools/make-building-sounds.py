"""生成小镇 18 种建筑的专属程序化工作音效（32000Hz 16-bit 单声道 WAV）。

参照 tools/make-worker-sounds.py 的 numpy + scipy.signal Foley 合成方式，
为每种建筑分配独立固定随机种子，确保结果完全可复现且听感自然克制。
"""

import argparse
from pathlib import Path
import wave

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 32000
OUT = Path(__file__).resolve().parents[1] / "assets/audio/sfx/buildings"
PEAK_LIMIT = 27200  # 留出约 -1.6 dBFS 安全余量，杜绝 16-bit 削波


def _bandpass(sig: np.ndarray, low: float, high: float, order: int = 2) -> np.ndarray:
    nyq = RATE * 0.5
    sos = butter(order, [max(10.0, low) / nyq, min(nyq - 100.0, high) / nyq], btype="bandpass", output="sos")
    return sosfilt(sos, sig)


def _lowpass(sig: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    nyq = RATE * 0.5
    sos = butter(order, min(nyq - 100.0, cutoff) / nyq, btype="lowpass", output="sos")
    return sosfilt(sos, sig)


def _highpass(sig: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    nyq = RATE * 0.5
    sos = butter(order, max(10.0, cutoff) / nyq, btype="highpass", output="sos")
    return sosfilt(sos, sig)


def _noise(rng: np.random.Generator, length: int, low: float, high: float, order: int = 2) -> np.ndarray:
    return _bandpass(rng.normal(size=length), low, high, order=order)


def _env_attack_decay(t: np.ndarray, start: float, attack: float, decay: float) -> np.ndarray:
    age = np.maximum(0.0, t - start)
    active = (t >= start).astype(np.float64)
    return active * (1.0 - np.exp(-age * attack)) * np.exp(-age * decay)


def _env_window(t: np.ndarray, start: float, duration: float, power: float = 1.0) -> np.ndarray:
    u = np.clip((t - start) / max(1e-6, duration), 0.0, 1.0)
    mask = (t >= start) & (t <= start + duration)
    return np.where(mask, np.sin(np.pi * u) ** power, 0.0)


def _modal_hit(t: np.ndarray, start: float, modes: list[tuple[float, float, float]], attack: float = 1400.0) -> np.ndarray:
    """用多组非谐波阻尼正弦模态合成真实木头、石块或金属敲击声。"""
    age = np.maximum(0.0, t - start)
    active = (t >= start).astype(np.float64)
    onset = active * (1.0 - np.exp(-age * attack))
    out = np.zeros_like(t)
    for hz, decay, gain in modes:
        out += gain * np.sin(2.0 * np.pi * hz * age) * np.exp(-decay * age)
    return onset * out


def _bubble(t: np.ndarray, start: float, duration: float, f0: float, f1: float, gain: float) -> np.ndarray:
    """合成水泡上浮破裂的频率上扫 chirp 脉冲。"""
    mask = (t >= start) & (t < start + duration)
    out = np.zeros_like(t)
    if not np.any(mask):
        return out
    u = (t[mask] - start) / duration
    freq = f0 + (f1 - f0) * (u ** 1.35)
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    env = np.sin(np.pi * u) ** 0.9 * np.exp(-u * 1.4)
    out[mask] = gain * env * np.sin(phase)
    return out


def _soft_murmur(
    rng: np.random.Generator,
    t: np.ndarray,
    start: float,
    duration: float,
    pitch: float,
    formants: tuple[float, float, float],
    gain: float,
) -> np.ndarray:
    """合成远景柔和人声共振峰轮廓，用于广场与集市环境底垫。"""
    mask = (t >= start) & (t < start + duration)
    out = np.zeros_like(t)
    if not np.any(mask):
        return out
    u = (t[mask] - start) / duration
    f0 = pitch * (1.02 - 0.14 * u + 0.03 * np.sin(2.0 * np.pi * u))
    phase = 2.0 * np.pi * np.cumsum(f0) / RATE
    voiced = np.zeros_like(u)
    for h in range(1, 24):
        hz = h * f0
        weight = 0.08 * np.exp(-hz / 550.0)
        for center, width, fg in zip(formants, (115.0, 150.0, 210.0), (1.0, 0.45, 0.18)):
            weight += fg * np.exp(-0.5 * ((hz - center) / width) ** 2)
        voiced += weight * np.sin(h * phase) / (h ** 0.75)
    env = np.sin(np.pi * u) ** 0.85
    out[mask] = gain * env * (voiced + 0.04 * _noise(rng, len(u), 600.0, 2600.0))
    return out


def _finalize_and_save(
    name: str,
    samples: np.ndarray,
    target_peak: float = 0.80,
    fade_in_ms: float = 45.0,
    fade_out_ms: float = 110.0,
    max_freq: float = 10500.0,
) -> dict:
    """去直流、防高频刺耳、软限幅、头尾平滑淡入淡出，并写出 32kHz 16-bit 单声道 WAV。"""
    sig = samples.astype(np.float64)
    sig -= np.mean(sig)
    sig = _highpass(sig, 28.0, order=2)
    sig = _lowpass(sig, max_freq, order=2)

    # 先按 RMS 与峰值做克制软限幅，避免局部瞬态压低整体可听度，同时保持自然动态
    peak_raw = float(np.max(np.abs(sig)))
    if peak_raw < 1e-9:
        raise ValueError(f"{name}: 生成信号为空")
    sig = sig / peak_raw
    sig = np.tanh(sig * 1.45) / np.tanh(1.45)

    # 头尾使用半余弦平滑淡入淡出，彻底消除首尾截断爆音
    n_in = min(len(sig) // 4, max(1, int(RATE * fade_in_ms / 1000.0)))
    n_out = min(len(sig) // 3, max(1, int(RATE * fade_out_ms / 1000.0)))
    sig[:n_in] *= 0.5 * (1.0 - np.cos(np.pi * np.linspace(0.0, 1.0, n_in)))
    sig[-n_out:] *= 0.5 * (1.0 + np.cos(np.pi * np.linspace(0.0, 1.0, n_out)))

    peak_after = float(np.max(np.abs(sig)))
    scale = min(PEAK_LIMIT, int(32767 * target_peak)) / max(1e-9, peak_after)
    pcm = np.round(sig * scale).astype("<i2")

    out_path = OUT / f"{name}.wav"
    with wave.open(str(out_path), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        wav.writeframes(pcm.tobytes())

    max_abs = int(np.max(np.abs(pcm.astype(np.int32))))
    rms = float(np.sqrt(np.mean((pcm.astype(np.float64) / 32767.0) ** 2)))
    return {
        "name": name,
        "duration_s": len(pcm) / RATE,
        "peak_i16": max_abs,
        "peak_ratio": max_abs / 32767.0,
        "rms_dbfs": 20.0 * np.log10(max(1e-9, rms)),
        "size_bytes": out_path.stat().st_size,
    }


def make_residence(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """居民房：温暖壁炉柴火轻爆与木屋静谧。"""
    t = np.arange(int(RATE * 1.80)) / RATE
    # 温暖炉膛低频气流底垫
    hearth = _noise(rng, len(t), 55.0, 240.0) * (0.58 + 0.12 * np.sin(2.0 * np.pi * 0.9 * t))
    flame = _noise(rng, len(t), 280.0, 1450.0) * (0.20 + 0.08 * np.sin(2.0 * np.pi * 2.1 * t + 0.6))
    sig = hearth + flame

    # 错落有致的松木劈啪轻爆
    crackles = [0.18, 0.34, 0.58, 0.73, 0.96, 1.15, 1.38, 1.54]
    for st in crackles:
        jitter = rng.uniform(-0.02, 0.02)
        s = max(0.05, st + jitter)
        strength = rng.uniform(0.28, 0.65)
        pop_env = _env_attack_decay(t, s, 2800.0, rng.uniform(110.0, 210.0))
        sig += strength * pop_env * _noise(rng, len(t), 1500.0, 5000.0)
        # 偶发微弱木芯轻弹
        if strength > 0.48:
            sig += 0.24 * _modal_hit(t, s, [(420.0, 82.0, 0.5), (960.0, 120.0, 0.35)], attack=2000.0)

    # 极轻的木屋木梁微响
    sig += 0.20 * _modal_hit(t, 0.84, [(195.0, 28.0, 0.7), (390.0, 48.0, 0.3)], attack=900.0)
    return sig, {"target_peak": 0.74, "fade_in_ms": 80.0, "fade_out_ms": 140.0, "max_freq": 8500.0}


def make_farm(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """农场：镰刀割麦沙沙与微风。"""
    t = np.arange(int(RATE * 1.75)) / RATE
    # 田野麦浪柔和微风
    breeze_env = 0.24 + 0.12 * np.sin(2.0 * np.pi * 0.65 * t + 0.3)
    sig = breeze_env * _noise(rng, len(t), 220.0, 1300.0)

    # 两次舒缓的挥镰割麦：刃风掠过 + 干麦穗沙沙倒伏
    for start, amp in [(0.22, 1.0), (0.98, 0.86)]:
        # 镰刀刃高速划过麦秆的短促清脆摩擦
        blade_env = _env_window(t, start, 0.24, power=1.4)
        blade = blade_env * _noise(rng, len(t), 1900.0, 5600.0)
        # 极轻金属刃共鸣，点出镰刀质感而不刺耳
        blade_ring = _env_attack_decay(t, start + 0.03, 900.0, 18.0) * np.sin(2.0 * np.pi * 1680.0 * t) * 0.045
        # 麦秆聚束倾倒的干燥沙沙层
        stalks_env = _env_window(t, start + 0.11, 0.42, power=1.2)
        stalks = stalks_env * _noise(rng, len(t), 750.0, 3400.0)
        sig += amp * (0.62 * blade + blade_ring + 0.55 * stalks)

    return sig, {"target_peak": 0.78, "fade_in_ms": 60.0, "fade_out_ms": 130.0, "max_freq": 9200.0}


def make_kitchen(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """厨房：锅铲翻炒滋滋与炖煮沸腾。"""
    t = np.arange(int(RATE * 1.70)) / RATE
    # 热油底滋滋与温和汤锅底噪
    sizzle_base = (0.28 + 0.10 * np.sin(2.0 * np.pi * 1.6 * t)) * _noise(rng, len(t), 2100.0, 6800.0)
    simmer_base = 0.24 * _noise(rng, len(t), 150.0, 620.0)
    sig = sizzle_base + simmer_base

    # 两次锅铲翻炒：锅铲轻刮铁锅 + 热油瞬时翻腾滋滋
    for start, amp in [(0.26, 1.0), (0.96, 0.88)]:
        burst = _env_window(t, start + 0.03, 0.38, power=1.15) * _noise(rng, len(t), 2400.0, 7400.0)
        scrape = _modal_hit(t, start, [(490.0, 34.0, 0.42), (1120.0, 48.0, 0.30), (2180.0, 72.0, 0.18)], attack=1600.0)
        sig += amp * (0.65 * burst + 0.46 * scrape)

    # 炖煮错落气泡咕嘟
    for st in np.linspace(0.14, 1.48, 11):
        s = float(st + rng.uniform(-0.03, 0.03))
        f0 = float(rng.uniform(190.0, 310.0))
        sig += _bubble(t, s, rng.uniform(0.055, 0.095), f0, f0 * rng.uniform(1.65, 2.2), rng.uniform(0.16, 0.28))

    return sig, {"target_peak": 0.80, "fade_in_ms": 50.0, "fade_out_ms": 120.0, "max_freq": 9800.0}


def make_blacksmith(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """铁匠铺：铁砧清脆打铁铛铛与风箱。"""
    t = np.arange(int(RATE * 1.80)) / RATE
    # 风箱两段柔和送风呼呼声 + 暖炭火底噪
    bellows_1 = _env_window(t, 0.04, 0.56, power=1.5) * _noise(rng, len(t), 170.0, 920.0)
    bellows_2 = _env_window(t, 1.12, 0.58, power=1.5) * _noise(rng, len(t), 160.0, 860.0)
    sig = 0.26 * bellows_1 + 0.24 * bellows_2 + 0.08 * _noise(rng, len(t), 90.0, 420.0)

    # 铁砧打铁：主击、次击、一次轻修整击，真实非谐波铁砧模态 + 木砧墩低频沉震
    hits = [
        (0.24, 1.00, 1020.0),
        (0.84, 0.86, 1048.0),
        (1.26, 0.46, 1075.0),
    ]
    for start, amp, base_hz in hits:
        anvil = _modal_hit(
            t,
            start,
            [
                (base_hz, 6.2, 0.52),
                (base_hz * 2.36, 9.8, 0.34),
                (base_hz * 3.58, 16.0, 0.19),
                (base_hz * 4.92, 26.0, 0.10),
            ],
            attack=2800.0,
        )
        # 锤面接触瞬态冲击与木墩低沉托底
        impact = _env_attack_decay(t, start, 3600.0, 140.0) * _noise(rng, len(t), 1400.0, 5600.0)
        stump = _modal_hit(t, start, [(138.0, 28.0, 0.55), (275.0, 44.0, 0.24)], attack=1800.0)
        sig += amp * (0.78 * anvil + 0.38 * impact + 0.34 * stump)

    return sig, {"target_peak": 0.82, "fade_in_ms": 40.0, "fade_out_ms": 130.0, "max_freq": 9500.0}


def make_ironworks(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """炼铁厂：高炉轰鸣与铁水嘶响。"""
    t = np.arange(int(RATE * 1.85)) / RATE
    # 高炉鼓风低频厚重轰鸣（带缓慢脉动）
    pulse = 0.82 + 0.18 * np.sin(2.0 * np.pi * 1.8 * t)
    roar_low = pulse * _noise(rng, len(t), 48.0, 210.0)
    roar_mid = (0.55 + 0.20 * np.sin(2.0 * np.pi * 0.9 * t + 0.8)) * _noise(rng, len(t), 210.0, 680.0)
    furnace_hum = 0.12 * np.sin(2.0 * np.pi * 74.0 * t) + 0.06 * np.sin(2.0 * np.pi * 111.0 * t)
    sig = 0.68 * roar_low + 0.26 * roar_mid + furnace_hum

    # 炽热铁水倾倒入槽的绵长热嘶与蒸腾高潮
    pour_env = _env_window(t, 0.38, 1.18, power=1.35)
    hiss = pour_env * _noise(rng, len(t), 1250.0, 5400.0)
    # 熔铁溅落的细微火花轻爆
    sparks = np.zeros_like(t)
    for st in [0.56, 0.72, 0.91, 1.08, 1.24]:
        sparks += rng.uniform(0.20, 0.45) * _env_attack_decay(t, st, 2800.0, 170.0) * _noise(rng, len(t), 2000.0, 6200.0)
    sig += 0.56 * hiss + 0.30 * sparks

    return sig, {"target_peak": 0.81, "fade_in_ms": 75.0, "fade_out_ms": 140.0, "max_freq": 9200.0}


def make_warehouse(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """仓库：木箱码放沉闷撞击与推车木轮。"""
    t = np.arange(int(RATE * 1.75)) / RATE
    # 前段：推车木轮滚动辘辘声（带周期性木轮接缝颠簸）
    roll_env = _env_window(t, 0.06, 0.84, power=1.1)
    wheel_rattle = 0.65 + 0.35 * np.sin(2.0 * np.pi * 10.5 * t)
    cart = roll_env * wheel_rattle * _noise(rng, len(t), 85.0, 420.0)
    axle = roll_env * 0.26 * _noise(rng, len(t), 620.0, 1850.0)
    sig = 0.72 * cart + axle

    # 轮缘轻颠脉冲
    for st in np.arange(0.14, 0.76, 0.095):
        sig += 0.26 * _modal_hit(t, float(st), [(155.0, 48.0, 0.7), (360.0, 72.0, 0.3)], attack=1400.0)

    # 后段：木箱码放落位两声沉闷木体撞击 + 轻滑木面摩擦
    for start, amp, base in [(0.84, 1.0, 118.0), (1.26, 0.78, 134.0)]:
        thud = _modal_hit(
            t,
            start,
            [(base, 20.0, 0.68), (base * 1.85, 32.0, 0.42), (base * 3.45, 52.0, 0.22)],
            attack=1350.0,
        )
        scrape = _env_attack_decay(t, start - 0.05, 180.0, 22.0) * _noise(rng, len(t), 320.0, 1650.0)
        sig += amp * (0.78 * thud + 0.28 * scrape)

    return sig, {"target_peak": 0.81, "fade_in_ms": 45.0, "fade_out_ms": 115.0, "max_freq": 8200.0}


def make_retail_shop(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """零售铺：门铃铜铃清响与钱币轻碰。"""
    t = np.arange(int(RATE * 1.65)) / RATE
    # 室内安静木柜台微弱空气底垫
    sig = 0.05 * _noise(rng, len(t), 120.0, 680.0)

    # 推门铜铃清脆双摆余韵
    for start, amp, base in [(0.14, 1.0, 1840.0), (0.34, 0.64, 1865.0)]:
        bell = _modal_hit(
            t,
            start,
            [
                (base, 5.2, 0.56),
                (base * 1.50, 7.6, 0.30),
                (base * 2.24, 11.5, 0.16),
                (base * 2.98, 16.0, 0.08),
            ],
            attack=2600.0,
        )
        sig += amp * 0.72 * bell

    # 木门合页极轻一响
    sig += 0.18 * _modal_hit(t, 0.10, [(260.0, 42.0, 0.6), (610.0, 68.0, 0.35)], attack=1200.0)

    # 柜台数钱：几枚金属硬币清脆轻碰叠加木柜台落点
    coins = [(0.78, 1.0, 3150.0), (0.91, 0.82, 3420.0), (1.03, 0.68, 2980.0), (1.17, 0.56, 3680.0)]
    for start, amp, hz in coins:
        clink = _modal_hit(
            t,
            start,
            [(hz, 24.0, 0.52), (hz * 1.44, 34.0, 0.32), (hz * 1.92, 48.0, 0.16)],
            attack=3400.0,
        )
        wood_tap = _modal_hit(t, start, [(380.0, 68.0, 0.28)], attack=2000.0)
        sig += amp * (0.58 * clink + 0.16 * wood_tap)

    return sig, {"target_peak": 0.78, "fade_in_ms": 35.0, "fade_out_ms": 130.0, "max_freq": 10000.0}


def make_water_tower(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """供水塔：木水箱汩汩流水与抽水声。"""
    t = np.arange(int(RATE * 1.80)) / RATE
    # 木桶空腔流水柔和底垫
    cavity = _noise(rng, len(t), 150.0, 640.0) * (0.24 + 0.08 * np.sin(2.0 * np.pi * 1.2 * t))
    splash = _noise(rng, len(t), 850.0, 2900.0) * (0.12 + 0.06 * np.sin(2.0 * np.pi * 2.3 * t + 0.7))
    sig = cavity + splash

    # 两次木泵抽水涌流与木阀轻响
    for start, amp in [(0.24, 1.0), (1.00, 0.88)]:
        valve = _modal_hit(t, start, [(172.0, 24.0, 0.62), (345.0, 40.0, 0.34)], attack=1100.0)
        rush = _env_window(t, start + 0.05, 0.52, power=1.3) * _noise(rng, len(t), 260.0, 1450.0)
        sig += amp * (0.48 * valve + 0.48 * rush)

    # 圆润汩汩水流气泡
    for st in np.linspace(0.16, 1.56, 14):
        s = float(st + rng.uniform(-0.025, 0.025))
        f0 = float(rng.uniform(290.0, 480.0))
        sig += _bubble(t, s, rng.uniform(0.05, 0.09), f0, f0 * rng.uniform(1.6, 2.25), rng.uniform(0.22, 0.38))

    return sig, {"target_peak": 0.72, "fade_in_ms": 65.0, "fade_out_ms": 130.0, "max_freq": 8800.0}


def make_chemical_plant(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """化工厂：玻璃烧瓶咕嘟气泡与蒸汽轻泄。"""
    t = np.arange(int(RATE * 1.80)) / RATE
    # 温和液体沸腾底噪
    sig = 0.20 * _noise(rng, len(t), 260.0, 1250.0)

    # 玻璃烧瓶内错落咕嘟气泡，叠加极轻玻璃壁共振
    for st in np.linspace(0.10, 1.52, 16):
        s = float(st + rng.uniform(-0.022, 0.022))
        f0 = float(rng.uniform(320.0, 620.0))
        dur = float(rng.uniform(0.042, 0.085))
        gain = float(rng.uniform(0.20, 0.42))
        sig += _bubble(t, s, dur, f0, f0 * rng.uniform(1.75, 2.45), gain)
        if gain > 0.33:
            sig += 0.09 * _modal_hit(t, s + dur * 0.5, [(1960.0, 52.0, 0.6), (3180.0, 74.0, 0.3)], attack=2200.0)

    # 轻柔减压阀蒸汽泄放“嘶——”
    steam_env = _env_window(t, 0.80, 0.74, power=1.4)
    steam = steam_env * _noise(rng, len(t), 1850.0, 6200.0)
    valve_tick = _modal_hit(t, 0.79, [(1420.0, 65.0, 0.45), (2840.0, 90.0, 0.25)], attack=2600.0)
    sig += 0.52 * steam + 0.22 * valve_tick

    return sig, {"target_peak": 0.78, "fade_in_ms": 55.0, "fade_out_ms": 125.0, "max_freq": 9500.0}


def make_copper_smelter(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """炼铜厂：坩埚熔铜低频嗡鸣与冷却嘶声。"""
    t = np.arange(int(RATE * 1.85)) / RATE
    # 坩埚炉醇厚温暖低频嗡鸣（带细微热对流颤动，保持克制不过载）
    wobble = 1.0 + 0.008 * np.sin(2.0 * np.pi * 2.4 * t)
    phase = 2.0 * np.pi * np.cumsum(96.0 * wobble) / RATE
    hum = (
        0.22 * np.sin(phase)
        + 0.13 * np.sin(2.0 * phase + 0.4)
        + 0.07 * np.sin(3.0 * phase + 1.1)
        + 0.03 * np.sin(5.0 * phase)
    )
    furnace_air = 0.24 * _noise(rng, len(t), 75.0, 320.0)
    sig = hum + furnace_air

    # 熔铜入水槽冷却“嗤——”蒸汽嘶声 + 短暂沸水气泡
    quench_env = _env_attack_decay(t, 0.72, 24.0, 2.8) * (t < 1.72)
    quench_hiss = quench_env * _noise(rng, len(t), 1450.0, 5800.0)
    sig += 0.72 * quench_hiss

    for st in [0.80, 0.92, 1.06, 1.22, 1.38]:
        f0 = float(rng.uniform(260.0, 420.0))
        sig += _bubble(t, st, 0.065, f0, f0 * 1.9, 0.22)

    return sig, {"target_peak": 0.70, "fade_in_ms": 75.0, "fade_out_ms": 140.0, "max_freq": 9200.0}


def make_underground_mine(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """矿井：矿镐凿石与绞车铁链齿轮。"""
    t = np.arange(int(RATE * 1.85)) / RATE
    # 井下岩壁低沉微弱空气底垫
    sig = 0.22 * _noise(rng, len(t), 65.0, 260.0)

    # 前半段：两次矿镐凿击岩壁 + 碎石滚落
    for start, amp in [(0.18, 1.0), (0.64, 0.88)]:
        pick_tip = _modal_hit(t, start, [(2380.0, 26.0, 0.32), (3760.0, 42.0, 0.18)], attack=2600.0)
        rock_body = _modal_hit(t, start, [(185.0, 20.0, 0.64), (430.0, 36.0, 0.42)], attack=1600.0)
        rock_crack = _env_attack_decay(t, start, 2200.0, 62.0) * _noise(rng, len(t), 650.0, 3400.0)
        rubble = _env_window(t, start + 0.05, 0.28, power=1.35) * _noise(rng, len(t), 950.0, 4200.0)
        sig += amp * (0.42 * pick_tip + 0.56 * rock_body + 0.46 * rock_crack + 0.42 * rubble)

    # 后半段：矿井绞车棘轮齿轮咔哒与铁链牵引声
    for i, st in enumerate(np.arange(0.96, 1.56, 0.098)):
        amp = 0.95 if i % 2 == 0 else 0.74
        tooth = _modal_hit(
            t,
            float(st),
            [(780.0, 38.0, 0.52), (1640.0, 54.0, 0.36), (2950.0, 76.0, 0.20)],
            attack=2400.0,
        )
        chain = _env_attack_decay(t, float(st) + 0.015, 2000.0, 46.0) * _noise(rng, len(t), 2000.0, 5600.0)
        sig += amp * (0.56 * tooth + 0.36 * chain)

    return sig, {"target_peak": 0.82, "fade_in_ms": 40.0, "fade_out_ms": 120.0, "max_freq": 9600.0}


def make_tool_shop(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """工具店：砂轮打磨金属沙沙与工具轻敲。"""
    t = np.arange(int(RATE * 1.75)) / RATE
    # 砂轮稳定低转速基声
    wheel_spin = 0.16 * _noise(rng, len(t), 110.0, 420.0)
    sig = wheel_spin

    # 两段手压刃具打磨砂轮的柔和金属沙沙声
    grind_env = _env_window(t, 0.14, 0.48, power=1.25) + 0.88 * _env_window(t, 0.58, 0.50, power=1.25)
    grind_grain = grind_env * _noise(rng, len(t), 1350.0, 4700.0)
    # 轻微刀片贴合砂轮的金属薄鸣
    grind_ring = grind_env * 0.08 * (np.sin(2.0 * np.pi * 1920.0 * t) + 0.5 * np.sin(2.0 * np.pi * 2890.0 * t))
    sig += 0.62 * grind_grain + grind_ring

    # 工具轻敲校正（扳手/小锤轻叩两下）
    for start, amp, hz in [(1.18, 0.85, 1340.0), (1.39, 0.62, 1460.0)]:
        tap = _modal_hit(
            t,
            start,
            [(hz, 16.0, 0.52), (hz * 1.98, 25.0, 0.30), (hz * 3.12, 42.0, 0.14)],
            attack=2900.0,
        )
        sig += amp * 0.62 * tap

    return sig, {"target_peak": 0.79, "fade_in_ms": 45.0, "fade_out_ms": 120.0, "max_freq": 9200.0}


def make_task_square(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """任务广场：广场柔和集市环境与公告牌木铃。"""
    t = np.arange(int(RATE * 1.90)) / RATE
    # 开阔广场微风与远景低音量温暖人声氛围
    air = 0.14 * _noise(rng, len(t), 160.0, 900.0)
    sig = air
    sig += _soft_murmur(rng, t, 0.10, 0.52, 128.0, (340.0, 1020.0, 2100.0), 0.11)
    sig += _soft_murmur(rng, t, 0.78, 0.56, 168.0, (440.0, 1340.0, 2380.0), 0.09)
    sig += _soft_murmur(rng, t, 1.28, 0.44, 136.0, (380.0, 1140.0, 2200.0), 0.08)

    # 公告牌温润木铃：木框轻叩 + 清润小铜铃呼应
    for start, amp, wood_hz, bell_hz in [(0.30, 1.0, 560.0, 1440.0), (1.06, 0.74, 610.0, 1520.0)]:
        wood = _modal_hit(t, start, [(wood_hz, 24.0, 0.56), (wood_hz * 1.96, 40.0, 0.28)], attack=1800.0)
        chime = _modal_hit(
            t,
            start + 0.025,
            [(bell_hz, 5.8, 0.44), (bell_hz * 2.01, 9.2, 0.20), (bell_hz * 2.98, 15.0, 0.08)],
            attack=2200.0,
        )
        sig += amp * (0.54 * wood + 0.52 * chime)

    # 公告羊皮纸轻拂声
    paper = _env_window(t, 0.66, 0.24, power=1.3) * _noise(rng, len(t), 1200.0, 4400.0)
    sig += 0.24 * paper

    return sig, {"target_peak": 0.77, "fade_in_ms": 70.0, "fade_out_ms": 140.0, "max_freq": 8800.0}


def make_sawmill(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """木材加工厂：圆锯/往复锯拉木嘶嘶与木料轻响。"""
    t = np.arange(int(RATE * 1.80)) / RATE
    # 木工棚木屑与低频机架振动底噪
    sig = 0.14 * _noise(rng, len(t), 110.0, 460.0)

    # 三次节奏分明的往复拉锯锯木（推锯重、拉锯略轻）
    strokes = [(0.14, 0.38, 1.00, 310.0), (0.62, 0.36, 0.76, 355.0), (1.06, 0.34, 0.90, 325.0)]
    for start, dur, amp, blade_hz in strokes:
        env = _env_window(t, start, dur, power=1.15)
        teeth = env * _noise(rng, len(t), 850.0, 4100.0)
        # 锯片拉过原木的带谐波嘶鸣质感
        saw_vib = env * (0.20 * np.sin(2.0 * np.pi * blade_hz * t) + 0.11 * np.sin(2.0 * np.pi * blade_hz * 2.02 * t))
        wood_body = env * 0.28 * _noise(rng, len(t), 240.0, 820.0)
        sig += amp * (0.66 * teeth + saw_vib + wood_body)

    # 锯断木板轻落木料堆的干脆木块声
    plank_drop = _modal_hit(
        t,
        1.45,
        [(235.0, 32.0, 0.56), (520.0, 46.0, 0.36), (1040.0, 74.0, 0.18)],
        attack=1800.0,
    )
    sig += 0.66 * plank_drop

    return sig, {"target_peak": 0.80, "fade_in_ms": 45.0, "fade_out_ms": 115.0, "max_freq": 9200.0}


def make_foundry(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """炼钢厂：重型锻压闷锤与蒸汽喷射。"""
    t = np.arange(int(RATE * 1.90)) / RATE
    # 重工车间厚重低频底噪
    sig = 0.26 * _noise(rng, len(t), 45.0, 195.0)

    # 两次重型蒸汽锻压闷锤 + 紧随其后的干脆泄压蒸汽喷射
    for start, amp in [(0.26, 1.0), (1.08, 0.86)]:
        age = np.maximum(0.0, t - start)
        active = (t >= start).astype(np.float64)
        # 重锤下落低频频滑重击（58Hz -> 34Hz）
        sub_phase = 2.0 * np.pi * (34.0 * age + 24.0 * (1.0 - np.exp(-16.0 * age)) / 16.0)
        sub_thump = active * (1.0 - np.exp(-age * 900.0)) * np.exp(-age * 9.5) * np.sin(sub_phase)
        steel_dull = _modal_hit(t, start, [(158.0, 18.0, 0.55), (322.0, 28.0, 0.30), (690.0, 46.0, 0.16)], attack=2000.0)
        crush_noise = _env_attack_decay(t, start, 1800.0, 36.0) * _noise(rng, len(t), 120.0, 1100.0)

        # 泄压阀短促有力蒸汽喷射
        steam_start = start + 0.19
        steam_env = _env_attack_decay(t, steam_start, 55.0, 6.5) * (t < steam_start + 0.48)
        steam_jet = steam_env * _noise(rng, len(t), 1150.0, 5200.0)
        sig += amp * (0.82 * sub_thump + 0.54 * steel_dull + 0.36 * crush_noise + 0.58 * steam_jet)

    return sig, {"target_peak": 0.83, "fade_in_ms": 50.0, "fade_out_ms": 135.0, "max_freq": 9000.0}


def make_market(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """市场：热闹集市轻语与算盘钱袋。"""
    t = np.arange(int(RATE * 1.85)) / RATE
    # 热闹但克制的集市布篷空气与温和人声轻语层
    sig = 0.12 * _noise(rng, len(t), 180.0, 1100.0)
    murmurs = [
        (0.08, 0.42, 126.0, (320.0, 980.0, 2050.0), 0.18),
        (0.32, 0.46, 174.0, (460.0, 1380.0, 2450.0), 0.16),
        (0.84, 0.48, 142.0, (370.0, 1180.0, 2240.0), 0.17),
        (1.22, 0.44, 186.0, (490.0, 1460.0, 2520.0), 0.14),
    ]
    for st, dur, pitch, fmts, g in murmurs:
        sig += _soft_murmur(rng, t, st, dur, pitch, fmts, g)

    # 木算盘快速清脆拨珠声
    beads = [0.34, 0.41, 0.49, 0.58, 0.65, 0.74]
    for st in beads:
        hz = float(rng.uniform(1180.0, 1520.0))
        bead = _modal_hit(t, st, [(hz, 78.0, 0.56), (hz * 1.78, 115.0, 0.34)], attack=3600.0)
        sig += rng.uniform(0.55, 0.85) * bead

    # 皮革钱袋轻晃与铜币互碰
    pouch = _env_window(t, 1.06, 0.48, power=1.2) * _noise(rng, len(t), 520.0, 2200.0)
    sig += 0.24 * pouch
    for st in [1.12, 1.21, 1.31, 1.42]:
        hz = float(rng.uniform(2850.0, 3600.0))
        coin = _modal_hit(t, st, [(hz, 28.0, 0.48), (hz * 1.48, 44.0, 0.28)], attack=3200.0)
        sig += rng.uniform(0.36, 0.58) * coin

    return sig, {"target_peak": 0.79, "fade_in_ms": 55.0, "fade_out_ms": 130.0, "max_freq": 9400.0}


def make_workshop(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """工作坊：木工推刨沙沙与手工皮锤轻敲。"""
    t = np.arange(int(RATE * 1.75)) / RATE
    # 温暖安静的室内木工房底噪
    sig = 0.08 * _noise(rng, len(t), 120.0, 620.0)

    # 两次干爽顺滑的木工手推刨刮木刨花声
    for start, dur, amp in [(0.14, 0.44, 1.0), (0.64, 0.40, 0.84)]:
        env = _env_window(t, start, dur, power=1.15)
        plane_body = env * _noise(rng, len(t), 620.0, 2400.0)
        shaving = env * _noise(rng, len(t), 2200.0, 5200.0)
        # 刨底贴合木面起止轻触
        touch = _modal_hit(t, start, [(290.0, 48.0, 0.35), (640.0, 72.0, 0.20)], attack=1400.0)
        sig += amp * (0.58 * plane_body + 0.34 * shaving + 0.26 * touch)

    # 后段：手工皮锤轻敲木榫的两声温润厚实闷敲
    for start, amp, base in [(1.14, 0.92, 168.0), (1.40, 0.72, 182.0)]:
        mallet = _modal_hit(
            t,
            start,
            [(base, 26.0, 0.66), (base * 2.05, 42.0, 0.34), (base * 3.85, 70.0, 0.14)],
            attack=1300.0,
        )
        sig += amp * 0.84 * mallet

    return sig, {"target_peak": 0.80, "fade_in_ms": 45.0, "fade_out_ms": 120.0, "max_freq": 9000.0}


def make_ranch(rng: np.random.Generator) -> tuple[np.ndarray, dict]:
    """牧场：木栏轻响与草料沙沙牧场气息。"""
    t = np.arange(int(RATE * 1.80)) / RATE
    # 开阔草场柔和微风
    sig = (0.20 + 0.08 * np.sin(2.0 * np.pi * 0.7 * t)) * _noise(rng, len(t), 180.0, 1050.0)

    # 蓬松干草料分簇沙沙翻动声
    for start, dur, amp in [(0.18, 0.44, 0.90), (0.72, 0.46, 0.78), (1.24, 0.36, 0.62)]:
        hay = _env_window(t, start, dur, power=1.25) * _noise(rng, len(t), 780.0, 3500.0)
        sig += amp * 0.48 * hay

    # 两次原木围栏碰撞轻响
    for start, amp, base in [(0.52, 0.92, 205.0), (1.18, 0.72, 232.0)]:
        fence = _modal_hit(
            t,
            start,
            [(base, 24.0, 0.62), (base * 2.28, 42.0, 0.36), (base * 4.15, 68.0, 0.16)],
            attack=1600.0,
        )
        sig += amp * 0.68 * fence

    # 一声远处克制温润的牧场铜铃微颤，强化牧场辨识度
    cowbell = _modal_hit(
        t,
        0.92,
        [(840.0, 6.5, 0.42), (1410.0, 10.5, 0.24), (2180.0, 16.0, 0.10)],
        attack=1800.0,
    )
    sig += 0.26 * cowbell

    return sig, {"target_peak": 0.78, "fade_in_ms": 65.0, "fade_out_ms": 135.0, "max_freq": 8800.0}


# 严格对应 src/economy/economy.gd BUILDING_CATALOG 全部 18 种建筑 ID 及独立随机种子
BUILDERS = [
    ("residence", 71201, make_residence),
    ("farm", 71202, make_farm),
    ("kitchen", 71203, make_kitchen),
    ("blacksmith", 71204, make_blacksmith),
    ("ironworks", 71205, make_ironworks),
    ("warehouse", 71206, make_warehouse),
    ("retail_shop", 71207, make_retail_shop),
    ("water_tower", 71208, make_water_tower),
    ("chemical_plant", 71209, make_chemical_plant),
    ("copper_smelter", 71210, make_copper_smelter),
    ("underground_mine", 71211, make_underground_mine),
    ("tool_shop", 71212, make_tool_shop),
    ("task_square", 71213, make_task_square),
    ("sawmill", 71214, make_sawmill),
    ("foundry", 71215, make_foundry),
    ("market", 71216, make_market),
    ("workshop", 71217, make_workshop),
    ("ranch", 71218, make_ranch),
]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", nargs="*", help="仅生成指定建筑 ID 列表")
    args = parser.parse_args()

    OUT.mkdir(parents=True, exist_ok=True)
    selected = set(args.only) if args.only else None

    for name, seed, builder in BUILDERS:
        if selected is not None and name not in selected:
            continue
        rng = np.random.default_rng(seed)
        samples, opts = builder(rng)
        stats = _finalize_and_save(name, samples, **opts)
        print(
            f"{stats['name']:18s} "
            f"dur={stats['duration_s']:.2f}s "
            f"peak={stats['peak_i16']:5d} ({stats['peak_ratio']:.3f}) "
            f"rms={stats['rms_dbfs']:6.1f}dBFS "
            f"size={stats['size_bytes']:6d}B"
        )


if __name__ == "__main__":
    main()
