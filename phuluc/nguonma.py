"""Gắn nguồn cho các khối mã trích trong 13 chương: tìm mỗi khối minted (solidity, python)
trong các kho mã ở đúng phiên bản của sách (code-uniswap/VERSIONS.md) và chèn ngay sau khối một dòng

    \\nguonma{kho}{đường dẫn}{dòng bắt đầu}

Chạy từ thư mục gốc của sách:

    python3 code/phuluc/nguonma.py          # chèn hoặc cập nhật
    python3 code/phuluc/nguonma.py --kiem   # chỉ báo cáo, không sửa tệp

Chương trình xóa các dòng \\nguonma cũ trước khi chèn, nên chạy lại được sau khi đổi phiên
bản mã nguồn hoặc sửa nội dung chương. Khối không tìm được nguồn được liệt kê ở cuối."""
import collections, glob, os, re, sys

CHECK = "--kiem" in sys.argv
E = "code-uniswap"
# kho -> (thư mục gốc, mẫu tệp, các tiền tố bỏ qua). Tên kho trùng macro \\nguonma@<kho> trong preamble.tex.
REPOS = {
    "vhai": (f"{E}/v2-core", ["contracts/**/*.sol"], ("contracts/test/",)),
    "vhaip": (f"{E}/v2-periphery", ["contracts/**/*.sol"], ("contracts/test/", "contracts/examples/")),
    "vba": (f"{E}/v3-core", ["contracts/**/*.sol"], ("contracts/test/",)),
    "vbap": (f"{E}/v3-periphery", ["contracts/**/*.sol"], ("contracts/test/",)),
    "vbon": (f"{E}/v4-core", ["src/**/*.sol"], ("src/test/",)),
    "vbonp": (f"{E}/v4-periphery", ["src/**/*.sol"], ()),
    "ur": (f"{E}/universal-router", ["contracts/**/*.sol"], ("contracts/test/",)),
    "slib": (f"{E}/solidity-lib", ["contracts/libraries/*.sol"], ()),
    "permit": (f"{E}/permit2", ["src/**/*.sol"], ()),
    "x": (f"{E}/UniswapX", ["src/**/*.sol"], ()),
    "cuvba": (f"{E}/v3-core-tob005", ["contracts/**/*.sol"], ("contracts/test/",)),
    "cuxa": (f"{E}/UniswapX-v1.0.0", ["src/**/*.sol"], ()),
    "sach": ("code", ["ch*/**/*.sol", "ch*/**/*.py", "pl[bcdf]/*.sol", "pl[bcdf]/*.py", "thuvien/**/*.sol"], ("ch12/cu/out/", "ch12/cu/cache/")),
}
KHAC = {}
UNI = ("slib", "vhai", "vhaip", "vba", "vbap", "vbon", "vbonp", "ur", "permit", "x", "cuvba", "cuxa")
LANG_REPOS = {"solidity": UNI + ("sach",), "python": ("sach",)}


def norm(line, lang):
    """Chuẩn hóa một dòng mã: bỏ chú thích cuối dòng và khoảng trắng thừa."""
    s = line.replace("\t", " ")
    cut = "#" if lang == "python" else "//"
    i = s.find(cut)
    if i >= 0 and (lang != "python" or s[:i].count('"') % 2 == 0):
        s = s[:i]
    return re.sub(r"\s+", " ", s).strip()


def significant(s):
    if s.startswith(("pragma ", "package ", "import ")) or "SPDX-License" in s:
        return False  # dòng khuôn mẫu, tệp nào cũng có
    return len(s) >= 10 and "..." not in s and not re.fullmatch(r"[{}()\[\];, ]*", s)


index = collections.defaultdict(lambda: collections.defaultdict(list))  # kho -> dòng -> [(tệp, số dòng)]
for repo, (root, pats, skip) in REPOS.items():
    for pat in pats:
        for path in glob.glob(f"{root}/{pat}", recursive=True):
            rel = path[len(root) + 1:]
            if skip and rel.startswith(skip):
                continue
            lang = "python" if rel.endswith(".py") else "solidity"
            try:
                lines = open(path, encoding="utf8").read().split("\n")
            except UnicodeDecodeError:
                continue
            for n, line in enumerate(lines, 1):
                s = norm(line, lang)
                if significant(s):
                    index[repo][s].append((rel, n))


def locate(block, lang):
    sig = [s for s in (norm(l, lang) for l in block) if significant(s)]
    if len(sig) < 2:
        return None, sig
    best = None
    for repo in LANG_REPOS[lang]:
        idx = index[repo]
        per_file = collections.Counter()
        for s in sorted(set(sig)):  # thứ tự cố định, để các lần chạy cho cùng kết quả
            for f in sorted({f for f, _ in idx.get(s, [])}, key=lambda f: f):
                per_file[f] += 1
        for f, cnt in per_file.most_common(3):
            # vị trí bắt đầu: lần xuất hiện của dòng khớp đầu tiên có nhiều dòng sau đó nằm gần nhất
            first = next(s for s in sig if any(g == f for g, _ in idx.get(s, [])))
            cand = [n for g, n in idx[first] if g == f]
            others = [[n for g, n in idx.get(s, []) if g == f] for s in set(sig)]
            score, start = max((sum(any(p <= n <= p + 400 for n in o) for o in others), -p) for p in cand)
            key = (score, repo == LANG_REPOS[lang][0])
            if best is None or key > best[0]:
                best = (key, repo, f, -start, score)
    if best is None:
        return None, sig
    _, repo, f, start, score = best
    if score < max(2, (len(set(sig)) + 1) // 2):
        return None, sig
    return (repo, f, start, score, len(set(sig))), sig


# Khối bị rút gọn, ngắt dòng lại, hoặc có dòng đầu quá ngắn để dò tự động:
# (chương, đoạn văn bản có trong khối) -> [(kho, tệp, dấu hiệu, độ dời so với dòng chứa dấu hiệu)].
TAY = {
    # hai hàm nạp chồng nhận thanh khoản có dấu: dò tự động chọn nhầm bản không dấu ở dòng 153
    (3, "? -getAmount0Delta(sqrtRatioAX96, sqrtRatioBX96, uint128(-liquidity), false).toInt256()"): [("vba", "contracts/libraries/SqrtPriceMath.sol", ") internal pure returns (int256 amount0) {", -4)],
}
da_dung = set()


def manual(ch, block):
    text = "\n".join(block)
    for (c, mark), srcs in TAY.items():
        if c != ch or mark not in text:
            continue
        da_dung.add((c, mark))
        res = []
        for repo, f, m, d in srcs:
            for n, line in enumerate(open(f"{REPOS[repo][0] if repo in REPOS else KHAC[repo]}/{f}", encoding="utf8"), 1):
                if m in line:
                    res.append((repo, f, n + d))
                    break
            else:
                print(f"không tìm được dấu hiệu: ch{ch} {f} {m}", file=sys.stderr)
        return res
    return None


begin = re.compile(r"\\begin\{minted\}(?:\[[^\]]*\])?\{(\w+)\}")
tag = re.compile(r"^\\nguonma(?:tiep)?\{[^}]*\}\{[^}]*\}\{\d+\}\n", re.M)
total = found = 0
missing = []
# 13 chương và ba phụ lục có khối mã trích (B, C, D)
TEP = [(n, f"chapters/ch{n}/main.tex") for n in range(1, 14)] + \
      [("-" + t, f"chapters/{t}/main.tex") for t in ("appB", "appC", "appD")]

for ch, path in TEP:
    text = tag.sub("", open(path, encoding="utf8").read())
    lines = text.split("\n")
    out, i = [], 0
    while i < len(lines):
        m = begin.search(lines[i])
        out.append(lines[i])
        if not m or m.group(1) not in LANG_REPOS:
            i += 1
            continue
        j = i + 1
        while "\\end{minted}" not in lines[j]:
            out.append(lines[j])
            j += 1
        out.append(lines[j])
        total += 1
        tay = manual(ch, lines[i + 1:j])
        if tay:
            found += 1
            for thu_tu, (repo, f, start) in enumerate(tay):
                lenh = "nguonmatiep" if thu_tu else "nguonma"
                out.append(f"\\{lenh}{{{repo}}}{{{f}}}{{{start}}}")
                if CHECK:
                    print(f"ch{ch}:{i + 1:5d} {repo:4} {f}:{start}  (ánh xạ tay)")
            i = j + 1
            continue
        loc, sig = locate(lines[i + 1:j], m.group(1))
        if loc:
            found += 1
            repo, f, start, score, n = loc
            out.append(f"\\nguonma{{{repo}}}{{{f}}}{{{start}}}")
            if CHECK:
                print(f"ch{ch}:{i + 1:5d} {repo:4} {f}:{start}  ({score}/{n} dòng khớp)")
        else:
            missing.append((ch, i + 1, m.group(1), sig[0] if sig else "(khối quá ngắn)"))
        i = j + 1
    if not CHECK:
        open(path, "w", encoding="utf8").write("\n".join(out))
# Giả mã: \nguonalg{kho}{tệp}{dấu hiệu}{dòng}. Tìm lại dòng đầu tiên chứa dấu hiệu và cập nhật số dòng.
ROOTS = {k: v[0] for k, v in REPOS.items()}
ROOTS.update(KHAC)
for k in TAY:
    if k not in da_dung:
        print(f"ánh xạ tay không dùng tới: {k}", file=sys.stderr)
alg = re.compile(r"\\(nguonalg|nguondn)\{(\w+)\}\{([^}]*)\}\{([^}]*)\}\{(\d+)\}")
nalg = 0
for ch, path in TEP:
    text = open(path, encoding="utf8").read()

    def fix(m):
        global nalg
        cmd, repo, f, mark, old = m.groups()
        key = mark.replace("\\_", "_")
        for n, line in enumerate(open(f"{ROOTS[repo]}/{f}", encoding="utf8"), 1):
            if key in line:
                nalg += 1
                if str(n) != old:
                    print(f"ch{ch}: {f} {mark}: dòng {old} -> {n}", file=sys.stderr)
                return "\\" + cmd + "{" + repo + "}{" + f + "}{" + mark + "}{" + str(n) + "}"
        print(f"không tìm được dấu hiệu: ch{ch} {f} {mark}", file=sys.stderr)
        return m.group(0)

    new = alg.sub(fix, text)
    if new != text and not CHECK:
        open(path, "w", encoding="utf8").write(new)
print(f"{nalg} giả mã có dòng nguồn", file=sys.stderr)
print(f"{found}/{total} khối có nguồn", file=sys.stderr)
for ch, n, lang, first in missing:
    print(f"không tìm được: ch{ch}:{n} ({lang}) {first[:70]}", file=sys.stderr)
