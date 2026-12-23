"""Tính lại các con số của chương 9 và so với kết quả của PositionManager, router và quoter thật.

Đọc ch09/ket-qua/periphery-v4.txt (do `forge test` in ra). Chạy từ thư mục code/:

    python ch09/doi_chieu.py > ch09/ket-qua/doi-chieu.txt

Phần đầu tự mã hóa theo ABI chuỗi hành động MINT_POSITION + SETTLE_PAIR, không dùng thư viện nào,
và so từng byte với unlockData mà phép thử gửi cho PositionManager.
"""
import json, re, sys
sys.path.insert(0, "thuvien")
import v3toan as v
from v3toan import Q96, Q128

E18 = 10 ** 18
NHAT_KY = open("ch09/ket-qua/periphery-v4.txt", encoding="utf8").read()
VT = (("alice", 0, 27720, 2000), ("bob", 13800, 13920, 10000), ("carol", 13200, 13800, 3000))


def khoi(ten):
    return NHAT_KY.split("\n  " + ten + "\n", 1)[1].split("[PASS]", 1)[0]


def doc(ten_khoi, ten, lan=-1):
    return int(re.findall(r"\b" + ten + r" (-?\d+)", khoi(ten_khoi))[lan])


def chuoi(ten_khoi, ten):
    return re.search(r"\b" + ten + r" (\S+)", khoi(ten_khoi)).group(1)


def tp(x, n=6):
    return f"{x / E18:.{n}f}"


# ---------------------------------------------------------------- mã hóa ABI tối thiểu
def tu(x):  # một từ 32 byte từ số nguyên (âm: bù hai)
    return (x % (1 << 256)).to_bytes(32, "big")


def bytes_dong(b):  # kiểu bytes: độ dài, sau đó dữ liệu đệm 0 bên phải tới bội của 32
    return tu(len(b)) + b + b"\x00" * (-len(b) % 32)


def mang_bytes(ds):  # kiểu bytes[]: số phần tử, bảng độ lệch, các phần tử
    than = [bytes_dong(x) for x in ds]
    lech, o = [], 32 * len(ds)
    for t in than:
        lech.append(tu(o))
        o += len(t)
    return tu(len(ds)) + b"".join(lech) + b"".join(than)


def unlock_data(hanh_dong, tham_so):  # abi.encode(bytes actions, bytes[] params)
    a = bytes_dong(bytes(hanh_dong))
    return tu(0x40) + tu(0x40 + len(a)) + a + mang_bytes(tham_so)


print("MA_HOA  (MINT_POSITION = 0x02, SETTLE_PAIR = 0x0d)")
that = bytes.fromhex(chuoi("MINT", "unlockData")[2:])
# địa chỉ hai token, PoolKey và người nhận lấy từ chính dữ liệu thật: 5 từ của khóa nằm ngay sau độ dài của params[0]
dau = 32 * 8  # 2 từ đầu + 2 từ của actions + 1 từ số phần tử + 2 từ độ lệch + 1 từ độ dài params[0]
khoa = [int.from_bytes(that[dau + 32 * i: dau + 32 * (i + 1)], "big") for i in range(5)]
print("PoolKey trong du lieu: currency0", hex(khoa[0]), " currency1", hex(khoa[1]), " fee", khoa[2], " tickSpacing", khoa[3], " hooks", hex(khoa[4]))
BOB = 0xB0B
TOI_DA = (1 << 128) - 1
p0 = b"".join(tu(x) for x in khoa) + tu(13800) + tu(13920) + tu(10000 * E18) + tu(TOI_DA) + tu(TOI_DA) + tu(BOB) + tu(12 * 32) + tu(0)
p1 = tu(khoa[0]) + tu(khoa[1])
tinh = unlock_data([0x02, 0x0D], [p0, p1])
print("do_dai: tu ma hoa", len(tinh), " that", len(that), " = 24 tu 32 byte:", len(tinh) == 24 * 32)
print("khop_tung_byte:", tinh == that)
print("tu 0 (do lech cua actions) =", int.from_bytes(tinh[0:32], "big"), "  tu 1 (do lech cua params) =", int.from_bytes(tinh[32:64], "big"))
print("tu 2 (do dai actions) =", int.from_bytes(tinh[64:96], "big"), "  tu 3 =", "0x" + tinh[96:128].hex()[:8] + "...")
print("do_dai params[0] =", len(p0), "byte (13 tu)  params[1] =", len(p1), "byte")

print("\nPOSITION_INFO  (200 bit poolId | 24 bit tickUpper | 24 bit tickLower | 8 bit hasSubscriber)")
info = int(chuoi("MINT", "bob_positionInfo"), 16)
pid = int(chuoi("MINT", "poolId"), 16)


def co_dau24(x):
    return x - (1 << 24) if x >> 23 else x


print("hasSubscriber", info & 0xFF, " tickLower", co_dau24((info >> 8) & 0xFFFFFF), " tickUpper", co_dau24((info >> 32) & 0xFFFFFF))
print("poolId_25_byte_cao", hex(info >> 56), " khop_25_byte_cao_cua_PoolId:", info >> 56 == pid >> 56)

print("\nMINT  (vi the cua Bob, L = 10000 tren [13800, 13920), can gia 2)")
s0 = 2 * Q96
sa, sb = v.get_sqrt_ratio_at_tick(13800), v.get_sqrt_ratio_at_tick(13920)
n0, n1 = v.get_amount0_delta(s0, sb, 10000 * E18, True), v.get_amount1_delta(sa, s0, 10000 * E18, True)
print("bob_tra", n0, n1, f"({tp(n0)} A, {tp(n1)} B)", " khop:", n0 == doc("MINT", "bob_tra_A") and n1 == doc("MINT", "bob_tra_B"))

print("\nDOI  (Dave doi 100 A qua router toi thieu; sau do doi nguoc 400 B)")
p = v.PoolViThe(3000, 60, s0)
for ten, a, b, L in VT:
    p.sua(ten, a, b, L * E18)
_, ra = p.swap(True, 100 * E18)
print("nhan_B", -ra, " khop:", -ra == doc("DOI", "dave_nhan_B"), " tick", p.tick)
p_sau1 = (p.s, p.tick)
a_ra, _ = p.swap(False, 400 * E18)
print("doi_nguoc_nhan_A", -a_ra, " khop:", -a_ra == doc("DOI", "doi_nguoc_400_B_nhan_A"))

print("\nVONG_DOI  (sau lenh doi 100 A)")
p = v.PoolViThe(3000, 60, s0)
for ten, a, b, L in VT:
    p.sua(ten, a, b, L * E18)
p.swap(True, 100 * E18)
phi_alice = p.sua("alice", 0, 27720, 0)["no"][0]
print("alice_thu_phi", phi_alice, " khop:", phi_alice == doc("VONG_DOI", "alice_thu_phi_A"))
phi_carol = p.sua("carol", 13200, 13800, 0)["no"][0]
goc = v.get_amount0_delta(v.get_sqrt_ratio_at_tick(13200), v.get_sqrt_ratio_at_tick(13800), 300 * E18, True)
print("carol_tang_300: goc can nap", goc, f"({tp(goc)} A)", " phi dang cho", phi_carol, f"({tp(phi_carol)} A)", " phai tra", goc - phi_carol,
      " khop:", goc - phi_carol == doc("VONG_DOI", "carol_tang_300_tra_A"))
phi_bob = p.sua("bob", 13800, 13920, 0)["no"][0]
rut = v.get_amount0_delta(sa, sb, 10000 * E18, False)
print("bob_huy: goc", rut, " phi", phi_bob, " tong", rut + phi_bob, " khop:", rut + phi_bob == doc("VONG_DOI", "bob_huy_nhan_A"))

print("\nQUOTER")
p = v.PoolViThe(3000, 60, s0)
for ten, a, b, L in VT:
    p.sua(ten, a, b, L * E18)
_, ra = p.swap(True, 100 * E18)
ra_100 = ra
print("bao_gia_100_A", -ra, " khop:", -ra == doc("QUOTER", "bao_gia_100_A_ra_B"))
p = v.PoolViThe(3000, 60, s0)
for ten, a, b, L in VT:
    p.sua(ten, a, b, L * E18)
vao, _ = p.swap(True, -50 * E18)
print("bao_gia_nhan_50_B_can_A", vao, " khop:", vao == doc("QUOTER", "bao_gia_can_A_de_nhan_50_B"))

print("\nTRICH_PHAN  (TAKE_PORTION 25 phan van cua luong ra)")
phan = -ra_100 * 25 // 10000
print("erin_nhan", phan, " dave_nhan", -ra_100 - phan, " khop:", phan == doc("TRICH_PHAN", "erin_nhan_B") and -ra_100 - phan == doc("TRICH_PHAN", "dave_nhan_B"))

print("\nDO_DAI  (tinh bang bo ma hoa o dau tep)")
p_doi = tu(0x20) + b"".join(tu(x) for x in khoa) + tu(1) + tu(100 * E18) + tu(0) + tu(9 * 32) + tu(0)
doi = unlock_data([0x06, 0x0C, 0x0F], [p_doi, tu(khoa[0]) + tu(100 * E18), tu(khoa[1]) + tu(0)])
print("SWAP_EXACT_IN_SINGLE + SETTLE_ALL + TAKE_ALL:", len(doi), "byte =", len(doi) // 32, "tu;  khop do dai that:", len(doi) == doc("DOI", "do_dai_unlockData"))
huy = unlock_data([0x03, 0x11], [tu(2) + tu(0) + tu(0) + tu(4 * 32) + tu(0), tu(khoa[0]) + tu(khoa[1]) + tu(BOB)])
print("BURN_POSITION + TAKE_PAIR:", len(huy), "byte =", len(huy) // 32, "tu")

print("\nPOSITION_INFO_AM  (tick am: tickLower = -120, tickUpper = 60, cung pool)")
am = (pid >> 56 << 56) | ((60 & 0xFFFFFF) << 32) | ((-120 & 0xFFFFFF) << 8)
print("info", hex(am), " 8 byte thap", hex(am & (2**64 - 1)), " giai ma:", co_dau24((am >> 8) & 0xFFFFFF), co_dau24((am >> 32) & 0xFFFFFF))

print("\nGAS  (so cua chuoi thu)")
print("mint_qua_PositionManager", doc("GAS_MINT", "gas_mint"), "  doi_qua_router_toi_thieu", doc("GAS_DOI", "gas_doi"),
      "  quoter_uoc_luong", doc("QUOTER", "gas_uoc_luong"))

print("\nKICH_CO  (ma chay cua cac hop dong, byte; gioi han EIP-170 la 24576)")
for ten in ("PositionManager", "V4Quoter", "StateView", "RouterToiThieu", "Permit2", "PoolManager"):
    ma = json.load(open(f"out/{ten}.sol/{ten}.json"))["deployedBytecode"]["object"]
    print(f"{ten} {(len(ma) - 2) // 2}")
