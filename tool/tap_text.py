#!/usr/bin/env python3
"""Toca no primeiro elemento da tela cujo texto/descrição contém a palavra dada."""
import re, subprocess, sys
word = sys.argv[1].lower()
subprocess.run(["adb", "shell", "uiautomator", "dump", "/sdcard/ui.xml"], capture_output=True)
xml = subprocess.run(["adb", "shell", "cat", "/sdcard/ui.xml"], capture_output=True, text=True).stdout
for m in re.finditer(r'<node [^>]*>', xml):
    node = m.group(0)
    txt = (re.search(r'text="([^"]*)"', node) or [None, ""])[1] + " " + (re.search(r'content-desc="([^"]*)"', node) or [None, ""])[1]
    if word in txt.lower():
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
        if b:
            x1, y1, x2, y2 = map(int, b.groups())
            x, y = (x1 + x2) // 2, (y1 + y2) // 2
            subprocess.run(["adb", "shell", "input", "tap", str(x), str(y)])
            print(f"tocou '{txt.strip()}' em {x},{y}")
            sys.exit(0)
print(f"não encontrou '{word}'")
print("\n".join(re.findall(r'(?:text|content-desc)="([^"]+)"', xml))[:2000])
