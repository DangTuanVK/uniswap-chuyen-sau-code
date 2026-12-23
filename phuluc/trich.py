"""Chèn mã trích nguyên văn vào một tệp .tex.

Mỗi dòng dạng
    %%TRICH <kho> <đường dẫn> <a-b[,c-d...]> [ngôn ngữ]
được thay bằng một khối minted chứa đúng các dòng đó của tệp nguồn (tab đổi thành 4 dấu
cách, bỏ lề chung), kèm dòng \\nguonma. Giữa hai đoạn không liền nhau chèn dòng `// ...`.

    python3 code/phuluc/trich.py vào.tex ra.tex
"""
import re, sys

GOC = {"vhai": "code-uniswap/v2-core", "vhaip": "code-uniswap/v2-periphery", "vba": "code-uniswap/v3-core",
       "vbap": "code-uniswap/v3-periphery", "vbon": "code-uniswap/v4-core", "vbonp": "code-uniswap/v4-periphery",
       "ur": "code-uniswap/universal-router", "permit": "code-uniswap/permit2", "x": "code-uniswap/UniswapX",
       "slib": "code-uniswap/solidity-lib", "sach": "code",
       "cuvba": "code-uniswap/v3-core-tob005", "cuxa": "code-uniswap/UniswapX-v1.0.0"}
out = []
for line in open(sys.argv[1], encoding="utf8").read().split("\n"):
    m = re.match(r"%%TRICH (\w+) (\S+) ([\d,\-]+)(?: (\w+))?\s*$", line)
    if not m:
        out.append(line)
        continue
    kho, tep, doan, lang = m.group(1), m.group(2), m.group(3), m.group(4) or ("python" if m.group(2).endswith(".py") else "solidity")
    src = open(f"{GOC[kho]}/{tep}", encoding="utf8").read().split("\n")
    khoi, dau = [], None
    for k, d in enumerate(doan.split(",")):
        a, b = (int(v) for v in d.split("-"))
        dau = dau or a
        doan_ma = [s.replace("\t", "    ").rstrip() for s in src[a - 1:b]]
        if k:
            le = re.match(r" *", next(s for s in doan_ma if s.strip())).group()
            khoi.append(le + ("# ..." if lang == "python" else "// ..."))
        khoi += doan_ma
    le = min(len(re.match(r" *", s).group()) for s in khoi if s.strip())
    out.append("\\begin{minted}{%s}" % lang)
    out += [s[le:] for s in khoi]
    out.append("\\end{minted}")
    out.append("\\nguonma{%s}{%s}{%d}" % (kho, tep, dau))
open(sys.argv[2], "w", encoding="utf8").write("\n".join(out))
