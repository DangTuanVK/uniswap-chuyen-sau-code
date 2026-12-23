"""Sửa sau khi trich.py chèn mã (chương 9).

1. Thu nhỏ cỡ chữ của các khối mã có dòng dài.
2. Thêm \\allowbreak vào tên dài trong \\texttt ở phần văn xuôi và bảng, để tên hàm không tràn lề.
"""
import re, sys

p = sys.argv[1]
L = open(p, encoding="utf8").read().split("\n")

# ---- 1. khối mã dài: cỡ footnotesize
MO = "\\begin{minted}{solidity}"
NHO = "\\begin{minted}[fontsize=\\footnotesize]{solidity}"
NGUONG = 100
i = 0
n_nho = 0
while i < len(L):
    if L[i] == MO:
        j = i + 1
        while not L[j].startswith("\\end{minted}"):
            j += 1
        if max(len(x) for x in L[i + 1:j]) > NGUONG:
            L[i] = NHO
            n_nho += 1
        # chuỗi chữ ký hàm dài không ngắt được ở khoảng trắng
        if any("permit(address,((address" in x for x in L[i + 1:j]):
            L[i] = "\\begin{minted}[fontsize=\\footnotesize, breakanywhere]{solidity}"
        i = j
    i += 1

# ---- 2. \allowbreak trong \texttt
TT = re.compile(r"\\texttt\{((?:[^{}]|\{[^{}]*\})*)\}")
LENH = re.compile(r"(\\[a-zA-Z]+ ?|\$[^$]*\$|\{[^{}]*\})")


def ngat(m):
    x = m.group(1)
    tran = re.sub(r"\\[a-zA-Z]+ ?|[{}$\\]", "", x)
    if len(tran) < 8 or "\\allowbreak" in x:
        return m.group(0)
    manh = LENH.split(x)
    for k in range(0, len(manh), 2):
        t = manh[k]
        t = re.sub(r"(?<=[a-z])(?=[A-Z])", r"\\allowbreak ", t)
        t = re.sub(r"(?<=[A-Za-z0-9])\.(?=[A-Za-z])", r".\\allowbreak ", t)
        t = re.sub(r"(?<=[A-Za-z0-9])/(?=[A-Za-z])", r"/\\allowbreak ", t)
        manh[k] = t
    y = "".join(manh)
    # sau \_ nằm giữa tên (không phải gạch dưới đầu tên)
    y = re.sub(r"(?<=[A-Za-z0-9])\\_(?=[A-Za-z0-9])", r"\\_\\allowbreak ", y)
    return "\\texttt{" + y + "}"


BO = ("\\caption", "\\section", "\\subsection", "\\chapter", "\\label", "\\node", "\\draw", "\\nguon", "%%", "\\KwInput", "\\KwOutput", "\\begin", "\\end", "\\foreach")
trong = None
n_tt = 0
for i, d in enumerate(L):
    s = d.strip()
    if trong:
        if s.startswith("\\end{" + trong + "}"):
            trong = None
        continue
    m = re.match(r"\\begin\{(minted|tikzpicture|algorithm)\}", s)
    if m:
        trong = m.group(1)
        continue
    if s.startswith(BO) or "\\begin{example}" in s:
        continue
    moi = TT.sub(ngat, d)
    if moi != d:
        n_tt += 1
        L[i] = moi
open(p, "w", encoding="utf8").write("\n".join(L))
print(f"hau ok: {n_nho} khoi ma thu nho, {n_tt} dong them allowbreak")
