"""So mã chạy của PoolManager do sách biên dịch với mã tại địa chỉ PoolManager trên mainnet.

Mã đã biên dịch lấy từ out/PoolManager.sol/PoolManager.json (chạy `forge build` trước). Hai vị trí
của biến immutable `original` (hợp đồng NoDelegateCall) chứa địa chỉ của chính hợp đồng, nên được
bỏ qua khi so. Chạy từ thư mục code/:

    python ch06/so_bytecode.py > ch06/ket-qua/so-bytecode.txt

Biến môi trường ETH_RPC_URL chọn nút RPC; mặc định là một nút công khai.
"""
import json, os, re, subprocess

RPC = os.environ.get("ETH_RPC_URL", "https://ethereum-rpc.publicnode.com")
NGUON = open("ch01/ket-qua/mainnet.txt", encoding="utf8").read()
DIA_CHI = re.search(r"^pool_manager (0x[0-9a-fA-F]{40})", NGUON, re.M).group(1)  # địa chỉ đã dùng ở chương 1


def cast(*a):
    r = subprocess.run(["cast", *a, "--rpc-url", RPC], capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(r.stderr.strip()[:300])
    return r.stdout.strip()


art = json.load(open("out/PoolManager.sol/PoolManager.json"))
ta = bytes.fromhex(art["deployedBytecode"]["object"][2:])
imm = art["deployedBytecode"].get("immutableReferences", {})
vi_tri = sorted((r["start"], r["length"]) for ds in imm.values() for r in ds)
KHOI = cast("block-number")  # nút công khai chỉ trả mã ở khối gần nhất
mang = bytes.fromhex(cast("code", DIA_CHI, "--block", KHOI)[2:])
NGAY = cast("block", KHOI, "--field", "timestamp")

print("rpc", RPC)
print("khoi", KHOI, " thoi_gian_unix", NGAY)
print("dia_chi", DIA_CHI)
print("do_dai_ban_bien_dich", len(ta))
print("do_dai_tren_mainnet", len(mang))
print("vi_tri_immutable", vi_tri)
che = bytearray(len(ta))
for s, n in vi_tri:
    for k in range(s, s + n):
        che[k] = 1
khac = [k for k in range(min(len(ta), len(mang))) if ta[k] != mang[k]]
ngoai = [k for k in khac if not che[k]]
print("so_byte_khac", len(khac))
print("so_byte_khac_ngoai_immutable", len(ngoai))
for s, n in vi_tri:
    print("immutable_tai", s, "mainnet", "0x" + mang[s:s + n].hex())
print("khop_ngoai_immutable", len(ta) == len(mang) and not ngoai)
