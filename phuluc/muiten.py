"""Trích các mũi tên của sơ đồ khối TikZ trong từng chương thành cặp (A, B) để đối chiếu với mã.

    python3 code/phuluc/muiten.py                 # in bảng cho mọi chương
    python3 code/phuluc/muiten.py --json ra.json  # ghi JSON: {chương: {nodes, edges}}

Mỗi chương lấy mọi tikzpicture có mũi tên kiểu mkgoi (liền) hoặc mkdl (đứt). Mũi tên là \\draw có
mkgoi, mkdl hoặc ->; điểm đầu và điểm cuối là nút đầu tiên và nút cuối cùng nêu trong lệnh vẽ. Cột kiểu
ghi dashed/dotted; cột nhãn ghi các node[...] {…} gắn trên mũi tên. Danh sách cặp đưa vào
công cụ kiểm hàng loạt (ví dụ check_call_edges của ScanPulse), sau đó đọc lại mã các cặp
không gọi trực tiếp hoặc không chắc chắn.
"""
import json
import os
import re
import sys

SACH = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
NGOAC = r'\{((?:[^{}]|\{(?:[^{}]|\{[^{}]*\})*\})*)\}'


def trich(ch):
    s = open(os.path.join(SACH, f"chapters/ch{ch}/main.tex"), encoding="utf8").read()
    # Sơ đồ khối của sách này: mọi tikzpicture có mũi tên kiểu mkgoi hoặc mkdl (định nghĩa ở preamble.tex).
    hinh = "\n".join(h for h in re.findall(r"\\begin\{tikzpicture\}.*?\\end\{tikzpicture\}", s, re.S)
                     if "mkgoi" in h or "mkdl" in h)
    if not hinh:
        return None
    nut = {}
    for m in re.finditer(r'\\node\[[^\]]*\]\s*\(([\w-]+)\)\s*(?:at\s*\([^)]*\)\s*)?' + NGOAC, hinh):
        nut.setdefault(m.group(1), " ".join(m.group(2).split()))
    canh = []
    for m in re.finditer(r'\\draw\[([^\]]*)\]([^;]*);', hinh):
        tuychon, than = m.groups()
        if "mkgoi" not in tuychon and "mkdl" not in tuychon and "->" not in tuychon:
            continue
        ten = [r for r in re.findall(r'\(([\w-]+)(?:\.[\w ]+)?\)', than) if r in nut]
        if len(ten) < 2:
            continue
        a, b = ten[0], ten[-1]
        if "<-" in tuychon and "->" not in tuychon:
            a, b = b, a
        canh.append({"tu": nut[a], "den": nut[b],
                     "kieu": "dashed" if ("dashed" in tuychon or "mkdl" in tuychon) else "dotted" if "dotted" in tuychon else "",
                     "nhan": re.findall(r'node\[[^\]]*\]\s*\{([^}]*)\}', than)})
    return {"nodes": nut, "edges": canh}


if __name__ == "__main__":
    ra = {ch: r for ch in range(1, 40) if os.path.exists(os.path.join(SACH, f"chapters/ch{ch}/main.tex"))
          for r in [trich(ch)] if r}
    if "--json" in sys.argv:
        json.dump(ra, open(sys.argv[sys.argv.index("--json") + 1], "w"), ensure_ascii=False, indent=1)
    for ch, r in ra.items():
        print(f"== Chương {ch}: {len(r['nodes'])} ô, {len(r['edges'])} mũi tên")
        for i, e in enumerate(r["edges"], 1):
            print(f"  {ch}.{i}  {e['tu']}  ->  {e['den']}  {e['kieu']}  {'; '.join(e['nhan'])}")
