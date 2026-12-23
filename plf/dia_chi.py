"""Phụ lục F: gom địa chỉ triển khai từ các kho của Uniswap và kiểm trên Ethereum mainnet.

Chạy từ thư mục code/ (cần `cast` của Foundry; bước kiểm trên chuỗi cần kết nối mạng):

    python plf/dia_chi.py            # ghi plf/ket-qua/dia-chi.txt và hai tệp bảng .tex
    python plf/dia_chi.py --khong-mang   # chỉ gom từ kho, bỏ bước kiểm trên chuỗi

Nguồn địa chỉ (đều ở ../repos, đầu nhánh chính; commit in ở đầu kết quả):
  universal-router/script/deployParameters/Deploy<Chuỗi>.s.sol   tham số dựng router: nhà máy, PoolManager, ...
  universal-router/deploy-addresses/<chuỗi>.json                  các bản Universal Router
  v3-periphery/deploys.md                                         SwapRouter, Quoter của v3
  UniswapX/README.md                                              reactor trên mainnet
Riêng UniswapV2Router02 không có trong các kho trên; địa chỉ lấy từ tài liệu của Uniswap và được kiểm
bằng lời gọi factory() và WETH() của chính hợp đồng đó.
"""
import json, os, re, subprocess, sys, time

R = "../repos"
RPC = os.environ.get("ETH_RPC_URL", "https://ethereum-rpc.publicnode.com")
CO_MANG = "--khong-mang" not in sys.argv
K = "plf/ket-qua"
V2_ROUTER02 = "0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D"

CHUOI = [("Ethereum", "Mainnet", "mainnet", 1), ("Optimism", "Optimism", "optimism", 10), ("BNB Chain", "BSC", "bsc", 56),
         ("Unichain", "Unichain", "unichain", 130), ("Polygon", "Polygon", "polygon", 137), ("Base", "Base", "base", 8453),
         ("Arbitrum One", "Arbitrum", "arbitrum", 42161)]
TRUONG = ["permit2", "weth9", "v2Factory", "v3Factory", "v4PoolManager", "v3NFTPositionManager", "v4PositionManager"]


def git(kho, *a):
    return subprocess.run(["git", "-C", f"{R}/{kho}", *a], capture_output=True, text=True).stdout.strip()


def tham_so(ten_tep):
    s = open(f"{R}/universal-router/script/deployParameters/Deploy{ten_tep}.s.sol").read()
    return {t: m.group(1) for t in TRUONG if (m := re.search(t + r": (0x[0-9a-fA-F]{40})", s))}


def cast(*a):
    for _ in range(4):
        r = subprocess.run(["cast", *a, "--rpc-url", RPC], capture_output=True, text=True)
        if r.returncode == 0:
            return r.stdout.strip()
        time.sleep(2)
    sys.exit("cast lỗi: " + " ".join(a) + "\n" + r.stderr)


out = []
p = out.append
p("Dia chi trien khai. Ngay chay: " + time.strftime("%Y-%m-%d", time.gmtime()))
for kho in ("universal-router", "v3-periphery", "UniswapX"):
    p(f"nguon {kho} {git(kho, 'rev-parse', '--short', 'HEAD')} {git(kho, 'log', '-1', '--format=%ad', '--date=short')}")
p("")

bang = {}
for ten, tep, js, cid in CHUOI:
    ts = tham_so(tep)
    ur = json.load(open(f"{R}/universal-router/deploy-addresses/{js}.json"))
    ts["UniversalRouterV2"] = ur.get("UniversalRouterV2", "")
    moi = [k for k in ur if k.startswith("UniversalRouterV2_")]
    ts["UniversalRouter moi nhat"] = f"{ur[moi[-1]]} ({moi[-1]})" if moi else ""
    bang[ten] = ts
    p(f"## {ten} (chain id {cid})")
    for k, v in ts.items():
        p(f"{k:26s} {v}")
    p("")

# v3-periphery/deploys.md: cột "Mainnet, Polygon, Optimism, Arbitrum, Testnets"
v3p = {}
for d in open(f"{R}/v3-periphery/deploys.md").read().split("\n"):
    m = re.match(r"\| \[(\w+)\]\([^)]*\)\s*\| `(0x[0-9a-fA-F]{40})`", d)
    if m:
        v3p[m.group(1)] = m.group(2)
p("## v3-periphery/deploys.md (Mainnet, Polygon, Optimism, Arbitrum)")
for k in ("UniswapV3Factory", "SwapRouter", "Quoter", "NonfungiblePositionManager", "TickLens", "V3Migrator"):
    p(f"{k:26s} {v3p[k]}")
p("")

# UniswapX/README.md: bảng "Ethereum Mainnet"
x = {}
doan = open(f"{R}/UniswapX/README.md").read().split("## Ethereum Mainnet")[1].split("\n## ")[0]
for d in doan.split("\n"):
    m = re.match(r"\| ([\w ]+?)\s*\| \[(0x[0-9a-fA-F]{40})\]", d)
    if m:
        x[m.group(1)] = m.group(2)
p("## UniswapX/README.md (Ethereum mainnet)")
for k, v in x.items():
    p(f"{k:30s} {v}")
p("")

mn = bang["Ethereum"]
kiem = []
if CO_MANG:
    khoi = cast("block-number")
    tg = time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(int(cast("block", khoi, "--field", "timestamp"))))
    p(f"## Kiem tren Ethereum mainnet: khoi {khoi}, {tg} UTC, rpc {RPC}")
    goi = lambda dc, ck: cast("call", dc, ck, "--block", khoi).split("\n")[0]
    co_ma = lambda dc: (len(cast("code", dc, "--block", khoi)) - 2) // 2

    ds = [("UniswapV2Factory", mn["v2Factory"]), ("UniswapV2Router02", V2_ROUTER02), ("UniswapV3Factory", mn["v3Factory"]),
          ("SwapRouter (v3)", v3p["SwapRouter"]), ("NonfungiblePositionManager", mn["v3NFTPositionManager"]),
          ("PoolManager (v4)", mn["v4PoolManager"]), ("PositionManager (v4)", mn["v4PositionManager"]),
          ("Permit2", mn["permit2"]), ("UniversalRouterV2", mn["UniversalRouterV2"]),
          ("UniversalRouter moi nhat", mn["UniversalRouter moi nhat"].split()[0]),
          ("V2DutchOrderReactor", x["V2 Dutch Order Reactor"]), ("ExclusiveDutchOrderReactor", x["Exclusive Dutch Order Reactor"]),
          ("V3DutchOrderReactor", x["V3 Dutch Order Reactor"]), ("WETH9", mn["weth9"])]
    for ten, dc in ds:
        n = co_ma(dc)
        kiem.append((ten, dc, n))
        p(f"{ten:28s} {dc}  ma chay {n} byte")
    p("")
    p("Doi chieu cheo (hop dong nay tro toi hop dong kia):")
    cheo = [("UniswapV2Router02.factory()", goi(V2_ROUTER02, "factory()(address)"), mn["v2Factory"]),
            ("UniswapV2Router02.WETH()", goi(V2_ROUTER02, "WETH()(address)"), mn["weth9"]),
            ("SwapRouter.factory()", goi(v3p["SwapRouter"], "factory()(address)"), mn["v3Factory"]),
            ("NonfungiblePositionManager.factory()", goi(mn["v3NFTPositionManager"], "factory()(address)"), mn["v3Factory"]),
            ("PositionManager.poolManager()", goi(mn["v4PositionManager"], "poolManager()(address)"), mn["v4PoolManager"]),
            ("PositionManager.permit2()", goi(mn["v4PositionManager"], "permit2()(address)"), mn["permit2"]),
            ("V2DutchOrderReactor.permit2()", goi(x["V2 Dutch Order Reactor"], "permit2()(address)"), mn["permit2"])]
    for ten, co, can in cheo:
        p(f"{ten:38s} {co}  khop: {co.lower() == can.lower()}")
        assert co.lower() == can.lower(), ten
    assert all(n > 0 for _, _, n in kiem)
    p("moi dia chi deu co ma chay; moi doi chieu cheo deu khop")
else:
    p("## Khong kiem tren chuoi (--khong-mang)")
open(f"{K}/dia-chi.txt", "w").write("\n".join(out) + "\n")

# ---- bảng LaTeX
tt = lambda a: "\\texttt{%s}" % a
with open(f"{K}/bang-mainnet.tex", "w") as f:
    for ten, dc, n in kiem:
        f.write(f"{ten.replace('moi nhat', 'mới nhất')} & {tt(dc)} & {n} \\\\\n")
with open(f"{K}/bang-chuoi.tex", "w") as f:
    nhan = [("v2Factory", "Nhà máy v2"), ("v3Factory", "Nhà máy v3"), ("v4PoolManager", "\\texttt{PoolManager}"),
            ("v4PositionManager", "\\texttt{PositionManager}"), ("UniversalRouterV2", "\\texttt{UniversalRouterV2}")]
    for i, (ten, tep, js, cid) in enumerate(CHUOI[1:]):
        if i:
            f.write("\\addlinespace\n")
        for j, (k, n) in enumerate(nhan):
            dau = f"{ten} ({cid})" if j == 0 else ""
            f.write(f"{dau} & {n} & {tt(bang[ten].get(k, '') or '--')} \\\\\n")
print(open(f"{K}/dia-chi.txt").read())
