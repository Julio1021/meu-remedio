#!/usr/bin/env python3
"""Gera os sons próprios do Meu Remédio (sintetizados aqui, sem amostras de terceiros).

  mr_lembrete — assinatura das doses: três notas de sino de vidro, "curta, curta, longa"
                (Dó6 → Sol6 → Mi6 com Dó7), quente e fácil de reconhecer.
  mr_aviso    — versão curta e suave (Sol6 → Mi6) para estoque, vencimento e resumo.

Uso:  python3 tool/gerar_sons.py   (precisa de numpy e ffmpeg)
Saída: platform/android/res/raw/mr_lembrete.ogg e mr_aviso.ogg
"""
import pathlib
import subprocess
import tempfile
import wave

import numpy as np

SR = 44100
ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "platform" / "android" / "res" / "raw"


def hz(semitones_from_a4):
    return 440.0 * 2 ** (semitones_from_a4 / 12)


C6, E6, G6, C7, C5, G5 = hz(15), hz(19), hz(22), hz(27), hz(3), hz(10)


def bell(freq, dur, amp=1.0, decay=0.9, bright=1.0):
    """Sino de vidro: parciais levemente inarmônicos com ataque de macete."""
    t = np.arange(int(SR * dur)) / SR
    partials = [(1.0, 1.0, 1.0), (2.0, 0.30 * bright, 0.55), (3.01, 0.10 * bright, 0.35),
                (4.17, 0.06 * bright, 0.22), (5.43, 0.025 * bright, 0.15)]
    out = np.zeros_like(t)
    for ratio, a, d in partials:
        out += a * np.sin(2 * np.pi * freq * ratio * t + ratio) * np.exp(-t / (decay * d))
    # ataque de 5 ms + "toque" do macete (ruído filtrado bem curto)
    attack = np.minimum(1.0, t / 0.005)
    click = np.random.default_rng(int(freq)).normal(0, 1, t.size) * np.exp(-t / 0.003) * 0.02
    tail = np.minimum(1.0, (t[-1] - t) / 0.12)  # sem estalo no fim da nota
    return amp * (out * attack + click) * tail


def pad(freq, dur, amp):
    """Fundo suave e quente sob a nota longa."""
    t = np.arange(int(SR * dur)) / SR
    env = np.minimum(1.0, t / 0.08) * np.exp(-t / 0.9) * np.minimum(1.0, (t[-1] - t) / 0.2)
    return amp * env * (np.sin(2 * np.pi * freq * t) + 0.25 * np.sin(2 * np.pi * 2 * freq * t))


def mix(total, events):
    buf = np.zeros(int(SR * total))
    for start, sig in events:
        i = int(SR * start)
        n = min(sig.size, buf.size - i)
        buf[i:i + n] += sig[:n]
    return buf


def finish(buf, fade=0.25):
    n = int(SR * fade)
    buf[-n:] *= np.linspace(1, 0, n) ** 2
    return buf / np.max(np.abs(buf)) * 0.89  # pico em -1 dBFS


def write(name, buf):
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        wav = pathlib.Path(d) / f"{name}.wav"
        with wave.open(str(wav), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((buf * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(wav), "-c:a", "libvorbis", "-q:a", "6",
                        str(OUT / f"{name}.ogg")], check=True)
    print("  ✓", OUT / f"{name}.ogg")


def lembrete():
    return finish(mix(2.3, [
        (0.00, bell(C6, 1.6, 0.75, decay=0.45)),
        (0.15, bell(G6, 1.6, 0.70, decay=0.45)),
        (0.34, bell(E6, 1.9, 0.85, decay=0.95)),
        (0.34, bell(C7, 1.9, 0.38, decay=0.70, bright=0.6)),
        (0.34, pad(C5, 1.9, 0.22)),
    ]))


def aviso():
    return finish(mix(1.2, [
        (0.00, bell(G6, 1.05, 0.6, decay=0.35, bright=0.7)),
        (0.14, bell(E6, 1.05, 0.75, decay=0.55, bright=0.7)),
        (0.14, pad(G5 / 2, 1.0, 0.12)),
    ]), fade=0.2)


if __name__ == "__main__":
    write("mr_lembrete", lembrete())
    write("mr_aviso", aviso())
