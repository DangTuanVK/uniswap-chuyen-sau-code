"""Tìm phần mã mà sách chưa nói tới: liệt kê hàm external/public của các hợp đồng chính ở mốc của sách
và đếm số lần tên hàm xuất hiện trong 13 chương và các phụ lục.

    python3 code/phuluc/chuanoi.py            # in các hàm có 0 lần nhắc, theo kho và tệp

Chỉ để lập danh sách đề xuất cho tác giả; một hàm không được nhắc chưa chắc là thiếu sót.
"""
import glob, re, collections

E = "code-uniswap"
KHO = {"v2-core": ["contracts/*.sol"], "v2-periphery": ["contracts/UniswapV2Router02.sol", "contracts/libraries/*.sol"],
       "v3-core": ["contracts/*.sol", "contracts/libraries/*.sol"],
       "v3-periphery": ["contracts/*.sol", "contracts/base/*.sol", "contracts/libraries/*.sol", "contracts/lens/*.sol"],
       "v4-core": ["src/*.sol", "src/libraries/*.sol", "src/types/*.sol"],
       "v4-periphery": ["src/*.sol", "src/base/*.sol", "src/libraries/*.sol", "src/lens/*.sol", "src/utils/*.sol"],
       "permit2": ["src/*.sol", "src/libraries/*.sol"],
       "universal-router": ["contracts/*.sol", "contracts/base/*.sol", "contracts/libraries/*.sol", "contracts/modules/**/*.sol"],
       "UniswapX": ["src/reactors/*.sol", "src/lib/*.sol", "src/base/*.sol", "src/lens/*.sol"]}
sach = ""
for p in glob.glob("chapters/ch[0-9]*/main.tex") + glob.glob("chapters/app*/main.tex") + ["chapters/appendix/main.tex"]:
    sach += open(p, encoding="utf8").read()
sach = sach.replace("\\allowbreak ", "").replace("\\allowbreak", "").replace("\\_", "_")
tu = collections.Counter(re.findall(r"[A-Za-z_][A-Za-z0-9_]*", sach))

tong = thieu = 0
for kho, mau in KHO.items():
    ra = []
    for m in mau:
        for tep in sorted(glob.glob(f"{E}/{kho}/{m}", recursive=True)):
            if "/test/" in tep or "/interfaces/" in tep:
                continue
            src = open(tep, encoding="utf8").read()
            ten_tep = tep.split("/")[-1][:-4]
            # hàm external/public trong hợp đồng; với thư viện lấy cả internal (được biên dịch vào nơi gọi)
            la_tv = re.search(r"^\s*library\s+\w+", src, re.M) is not None
            ds = []
            for f in re.finditer(r"function\s+(\w+)\s*\(([^)]*)\)([^{;]*)", src):
                ten, duoi = f.group(1), f.group(3)
                if la_tv or re.search(r"\b(external|public)\b", duoi):
                    ds.append(ten)
            ds = list(dict.fromkeys(ds))
            tong += len(ds)
            kn = [t for t in ds if tu[t] == 0]
            thieu += len(kn)
            if kn:
                ra.append((tep[len(E) + 1 + len(kho) + 1:], tu[ten_tep], len(ds), kn))
    print(f"## {kho}")
    for tep, nhac_tep, n, kn in ra:
        print(f"- `{tep}` (tên tệp được nhắc {nhac_tep} lần; {len(kn)}/{n} hàm chưa nhắc): " + ", ".join(kn))
    print()
print(f"Tổng: {tong} hàm, {thieu} hàm có 0 lần nhắc")
