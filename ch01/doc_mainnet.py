"""Đọc trạng thái của Uniswap v2, v3 và v4 trên Ethereum mainnet tại một khối cố định.

Chạy từ thư mục code/ (cần `cast` của Foundry và kết nối mạng):

    python ch01/doc_mainnet.py [số khối] > ch01/ket-qua/mainnet.txt

Biến môi trường ETH_RPC_URL chọn nút RPC; mặc định là một nút công khai. Nút công khai
thường chỉ giữ trạng thái của các khối gần đây, nên chạy lại với số khối cũ có thể báo lỗi;
kết quả của lần chạy dùng trong sách được lưu ở ch01/ket-qua/mainnet.txt.

Địa chỉ nhà máy v2, v3, WETH và Permit2 lấy từ tệp tham số triển khai của universal-router
ở phiên bản của sách; địa chỉ PoolManager v4 lấy từ cùng tệp ở đầu nhánh chính.
"""
import json, os, re, subprocess, sys, time

RPC = os.environ.get("ETH_RPC_URL", "https://ethereum-rpc.publicnode.com")
THAM_SO = "../code-uniswap/universal-router/script/deployParameters/DeployMainnet.s.sol"
ts = open(THAM_SO).read()
dc = lambda ten: re.search(ten + r": (0x[0-9a-fA-F]{40})", ts).group(1)
V2_FACTORY, V3_FACTORY, WETH = dc("v2Factory"), dc("v3Factory"), dc("weth9")
V4_MANAGER = "0x000000000004444c5dc75cB358380D2e3dE08A90"
USDC = "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48"

def cast(*a):
    for lan in range(4):
        r = subprocess.run(["cast", *a, "--rpc-url", RPC], capture_output=True, text=True)
        if r.returncode == 0:
            return r.stdout.strip()
        time.sleep(2)
    sys.exit("cast lỗi: " + " ".join(a) + "\n" + r.stderr)

KHOI = sys.argv[1] if len(sys.argv) > 1 else cast("block-number")
def goi(dia_chi, chu_ky, *tham_so):
    out = cast("call", dia_chi, chu_ky, *tham_so, "--block", KHOI)
    return [re.sub(r" \[.*\]$", "", d) for d in out.split("\n")]  # bỏ phần [1e18] mà cast in kèm

print("rpc", RPC)
print("khoi", KHOI)
print("thoi_gian_khoi_utc", time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(int(cast("block", KHOI, "--field", "timestamp")))))
print()
print("TOKEN")
for ten, a in (("USDC", USDC), ("WETH", WETH)):
    print(ten, a, "symbol", goi(a, "symbol()(string)")[0], "decimals", goi(a, "decimals()(uint8)")[0])

print()
print("V2")
print("nha_may", V2_FACTORY)
print("so_pool", goi(V2_FACTORY, "allPairsLength()(uint256)")[0])
print("feeTo", goi(V2_FACTORY, "feeTo()(address)")[0])
pair = goi(V2_FACTORY, "getPair(address,address)(address)", USDC, WETH)[0]
print("pool_USDC_WETH", pair)
t0 = goi(pair, "token0()(address)")[0]
r0, r1, tg = goi(pair, "getReserves()(uint112,uint112,uint32)")
print("token0", t0)
print("reserve0", r0)
print("reserve1", r1)
print("blockTimestampLast", tg)
assert t0.lower() == USDC.lower()
gia_v2 = (int(r0) / 1e6) / (int(r1) / 1e18)
print("gia_ETH_theo_USDC = (reserve0/1e6)/(reserve1/1e18) =", f"{gia_v2:.4f}")
print("tong_cung_co_phan", goi(pair, "totalSupply()(uint256)")[0])
print("kLast", goi(pair, "kLast()(uint256)")[0])
# mã chạy của pool trên mainnet so với bản dựng npm 1.0.1
ma = cast("code", pair, "--block", KHOI)
npm = "0x" + json.load(open("thuvien/v2/ban-dung/UniswapV2Pair.json"))["evm"]["deployedBytecode"]["object"]
print("ma_chay_mainnet_byte", len(ma) // 2 - 1)
print("ma_chay_npm_byte", len(npm) // 2 - 1)
print("ma_chay_mainnet_trung_ban_dung_npm", ma.lower() == npm.lower())

print()
print("V3")
print("nha_may", V3_FACTORY)
for phi in (100, 500, 3000, 10000):
    pool = goi(V3_FACTORY, "getPool(address,address,uint24)(address)", USDC, WETH, str(phi))[0]
    if int(pool, 16) == 0:
        print("phi", phi, "khong co pool")
        continue
    s0 = goi(pool, "slot0()(uint160,int24,uint16,uint16,uint16,uint8,bool)")
    L = goi(pool, "liquidity()(uint128)")[0]
    sqrtP, tick = int(s0[0]), int(s0[1])
    p_tho = (sqrtP / 2**96) ** 2           # token1/token0 trên đơn vị nhỏ nhất (WETH/USDC)
    gia = 1e12 / p_tho                     # USDC cho 1 ETH: 1e18 wei / p_tho, chia 1e6 đơn vị USDC
    print("phi", phi, "pool", pool)
    print("   sqrtPriceX96", sqrtP, "tick", tick, "liquidity", L)
    print("   gia_ETH_theo_USDC = 1e12/(sqrtPriceX96/2^96)^2 =", f"{gia:.4f}", " | 1e12/1.0001^tick =", f"{1e12 / 1.0001 ** tick:.4f}", " | 1e12/1.0001^(tick+1) =", f"{1e12 / 1.0001 ** (tick + 1):.4f}")
    for ten, a in (("USDC", USDC), ("WETH", WETH)):
        print("   so_du_" + ten, goi(a, "balanceOf(address)(uint256)", pool)[0])

print()
print("V4")
print("pool_manager", V4_MANAGER)
print("ma_chay_byte", len(cast("code", V4_MANAGER, "--block", KHOI)) // 2 - 1)
print("owner", goi(V4_MANAGER, "owner()(address)")[0])
print("protocolFeeController", goi(V4_MANAGER, "protocolFeeController()(address)")[0])
for ten, a in (("USDC", USDC), ("WETH", WETH)):
    print("so_du_" + ten, goi(a, "balanceOf(address)(uint256)", V4_MANAGER)[0])
print("so_du_ETH", cast("balance", V4_MANAGER, "--block", KHOI))
