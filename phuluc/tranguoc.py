"""Sinh bảng tra ngược của Phụ lục E: từ tệp mã nguồn của Uniswap về mục của sách.

Đọc mọi dòng \\nguonma, \\nguonmatiep, \\nguondn, \\nguonalg trong chapters/ch1..ch13/main.tex,
gắn mỗi dòng với nhãn sec: gần nhất phía trước, và ghi một longtable vào chapters/appE/bang.tex.

    python3 code/phuluc/tranguoc.py          (chạy từ thư mục sách, sau nguonma.py)
"""
import re, collections

KHO = [("vhai", "v2-core"), ("vhaip", "v2-periphery"), ("slib", "solidity-lib"), ("vba", "v3-core"), ("vbap", "v3-periphery"),
       ("vbon", "v4-core"), ("vbonp", "v4-periphery"), ("permit", "permit2"), ("ur", "universal-router"), ("x", "UniswapX"),
       ("cuvba", "v3-core ở commit e401f66a (trước khi sửa)"), ("cuxa", "UniswapX ở thẻ v1.0.0 (trước khi sửa)")]
MAU = [(re.compile(r"\\nguonma(?:tiep)?\{(\w+)\}\{([^}]*)\}\{(\d+)\}"), 3),
       (re.compile(r"\\nguon(?:dn|alg)\{(\w+)\}\{([^}]*)\}\{.*\}\{(\d+)\}\s*$"), 3)]

# tra[kho][tệp][nhãn mục] = [dòng, ...]
tra = collections.defaultdict(lambda: collections.defaultdict(lambda: collections.defaultdict(list)))
thu_tu = {}
for ch in range(1, 14):
    muc = None
    for dong in open(f"chapters/ch{ch}/main.tex", encoding="utf8"):
        m = re.search(r"\\label\{(sec:[^}]*)\}", dong)
        if m:
            muc = m.group(1)
            thu_tu.setdefault(muc, len(thu_tu))
        for mau, _ in MAU:
            m = mau.search(dong)
            if m and m.group(1) != "sach":
                tra[m.group(1)][m.group(2)][muc].append(int(m.group(3)))
                break

tt = lambda s: "\\texttt{%s}" % s.replace("_", "\\_").replace("/", "/\\allowbreak ")
out = ["% Sinh tự động bởi code/phuluc/tranguoc.py -- không sửa tay.",
       "\\begingroup\\small",
       "\\begin{longtable}{@{}p{0.54\\textwidth}p{0.14\\textwidth}p{0.09\\textwidth}r@{}}",
       "\\caption{Từ tệp mã nguồn về mục của sách. Cột Dòng ghi dòng đầu của mỗi đoạn được trích.}\\label{tab:appE-tra-nguoc}\\\\",
       "\\toprule", "\\textbf{Tệp} & \\textbf{Dòng} & \\textbf{Mục} & \\textbf{Trang} \\\\", "\\midrule", "\\endfirsthead",
       "\\toprule", "\\textbf{Tệp} & \\textbf{Dòng} & \\textbf{Mục} & \\textbf{Trang} \\\\", "\\midrule", "\\endhead",
       "\\bottomrule", "\\endfoot"]
so_tep = so_doan = 0
for kho, ten in KHO:
    if kho not in tra:
        continue
    out.append("\\multicolumn{4}{@{}l}{\\textbf{%s}} \\\\*" % ten)
    for tep in sorted(tra[kho]):
        so_tep += 1
        dau = True
        for muc in sorted(tra[kho][tep], key=lambda k: thu_tu[k]):
            ds = sorted(set(tra[kho][tep][muc]))
            so_doan += len(ds)
            out.append("%s & %s & \\ref{%s} & \\pageref{%s} \\\\" % (tt(tep) if dau else "", ", ".join(map(str, ds)), muc, muc))
            dau = False
    out.append("\\addlinespace")
out += ["\\end{longtable}", "\\endgroup", ""]
open("chapters/appE/bang.tex", "w", encoding="utf8").write("\n".join(out))
open("chapters/appE/so-lieu.tex", "w", encoding="utf8").write(
    "\\newcommand{\\appEsotep}{%d}\\newcommand{\\appEsodoan}{%d}\\newcommand{\\appEsokho}{%d}\n" % (so_tep, so_doan, len(tra)))
print(f"{so_tep} tệp, {so_doan} đoạn trích, {len(tra)} kho")
