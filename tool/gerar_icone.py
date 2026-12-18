#!/usr/bin/env python3
"""Gera os ícones do app (platform/android/res/mipmap-*) a partir do sino.

Uso: python3 tool/gerar_icone.py   (precisa de: pip install cairosvg pillow)
O sino é o mesmo de platform/android/icone.svg. S é a escala do sino no
ícone adaptativo; o script confere que ele cabe na área segura (raio 33 dp).
"""
import cairosvg, io, os, math
from PIL import Image
BELL = '''<circle cx="50" cy="19" r="4.5" fill="none" stroke="#111" stroke-width="3.5"/><path d="M50 23 C33 23 26 35 26 48 L26 58 C26 66 21 70 18 73 L82 73 C79 70 74 66 74 58 L74 48 C74 35 67 23 50 23 Z" fill="url(#lm)"/><rect x="16" y="70" width="68" height="9" rx="4.5" fill="#B2F03A"/><circle cx="50" cy="84" r="6" fill="#111"/><path d="M50 61 C40 54 37 49 40 45 C43 41 48 42 50 45 C52 42 57 41 60 45 C63 49 60 54 50 61 Z" fill="#111"/>'''
DEFS = '<defs><linearGradient id="lm" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#EFFF8A"/><stop offset="1" stop-color="#B2F03A"/></linearGradient></defs>'
# Silhueta para ícone temático (Android 13+): sino inteiro, coração vazado.
MONO = '''<circle cx="50" cy="19" r="4.5" fill="none" stroke="#000" stroke-width="3.5"/><path fill-rule="evenodd" d="M50 23 C33 23 26 35 26 48 L26 58 C26 66 21 70 18 73 L82 73 C79 70 74 66 74 58 L74 48 C74 35 67 23 50 23 Z M50 61 C40 54 37 49 40 45 C43 41 48 42 50 45 C52 42 57 41 60 45 C63 49 60 54 50 61 Z" fill="#000"/><rect x="16" y="70" width="68" height="9" rx="4.5" fill="#000"/><circle cx="50" cy="84" r="6" fill="#000"/>'''
S = float(os.environ.get('S', '0.77'))
CY = 52.25
def legacy():  # igual ao arquivo escolhido: quadrado branco arredondado
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 110 110">{DEFS}<rect width="110" height="110" rx="26" fill="#FFFFFF"/><g transform="translate(55,57) scale(1.28) translate(-50,-52)">{BELL}</g></svg>'
def fg(body, defs=DEFS):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108">{defs}<g transform="translate(54,54) scale({S}) translate(-50,{-CY})">{body}</g></svg>'
def png(svg, px):
    return Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode(), output_width=px, output_height=px))).convert('RGBA')
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'platform', 'android', 'res')
dens = {'mdpi':1,'hdpi':1.5,'xhdpi':2,'xxhdpi':3,'xxxhdpi':4}
for d,k in dens.items():
    p=f'{out}/mipmap-{d}'; os.makedirs(p, exist_ok=True)
    png(legacy(), round(48*k)).save(f'{p}/ic_launcher.png', optimize=True)
    png(fg(BELL), round(108*k)).save(f'{p}/ic_launcher_foreground.png', optimize=True)
    png(fg(MONO, ''), round(108*k)).save(f'{p}/ic_launcher_monochrome.png', optimize=True)
# Checagem: nada do sino fora do círculo seguro (raio 33 de 108).
im = png(fg(BELL), 432); a = im.split()[3]; W=432; c=W/2; worst=0
for y in range(W):
    for x in range(W):
        if a.getpixel((x,y))>8: worst=max(worst, math.hypot(x+.5-c,y+.5-c)/W*108)
print('S',S,'raio máximo (dp de 108):', round(worst,2), '(seguro <= 33)')
