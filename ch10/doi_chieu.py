"""Tính lại các con số của chương 10 và so với Permit2 và UniversalRouter thật.

Đọc ch10/ket-qua/universal-router.txt (do `forge test` in ra). Chạy từ thư mục code/:

    python ch10/doi_chieu.py > ch10/ket-qua/doi-chieu.txt

Không dùng thư viện ngoài: Keccak-256, mã hóa EIP-712 và phép khôi phục khóa công khai trên secp256k1
đều viết trong tệp này, để từng bước của một chữ ký Permit2 kiểm được bằng tay.
"""
import json, re, sys
sys.path.insert(0, "thuvien")
import v3toan as v
from v3toan import Q96

E18 = 10 ** 18
NHAT_KY = open("ch10/ket-qua/universal-router.txt", encoding="utf8").read()


def khoi(ten):
    return NHAT_KY.split("\n  " + ten + "\n", 1)[1].split("[PASS]", 1)[0]


def doc(ten_khoi, ten, lan=0):
    return int(re.findall(r"\b" + ten + r" (-?\d+)", khoi(ten_khoi))[lan])


def chuoi(ten_khoi, ten, lan=0):
    return re.findall(r"\b" + ten + r" (\S+)", khoi(ten_khoi))[lan]


# ---------------------------------------------------------------- Keccak-256 (FIPS 202 với đệm 0x01)
RC = [0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000, 0x000000000000808B, 0x0000000080000001,
      0x8000000080008081, 0x8000000000008009, 0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
      0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003, 0x8000000000008002, 0x8000000000000080,
      0x000000000000800A, 0x800000008000000A, 0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008]
XOAY = [[0, 36, 3, 41, 18], [1, 44, 10, 45, 2], [62, 6, 43, 15, 61], [28, 55, 25, 21, 56], [27, 20, 39, 8, 14]]
M64 = (1 << 64) - 1


def _rol(x, n):
    return ((x << n) | (x >> (64 - n))) & M64 if n else x


def _f(A):
    for rc in RC:
        C = [A[x][0] ^ A[x][1] ^ A[x][2] ^ A[x][3] ^ A[x][4] for x in range(5)]
        D = [C[(x - 1) % 5] ^ _rol(C[(x + 1) % 5], 1) for x in range(5)]
        A = [[A[x][y] ^ D[x] for y in range(5)] for x in range(5)]
        B = [[0] * 5 for _ in range(5)]
        for x in range(5):
            for y in range(5):
                B[y][(2 * x + 3 * y) % 5] = _rol(A[x][y], XOAY[x][y])
        A = [[B[x][y] ^ ((~B[(x + 1) % 5][y]) & B[(x + 2) % 5][y]) for y in range(5)] for x in range(5)]
        A[0][0] ^= rc
    return A


def keccak(du_lieu):
    toc = 136
    d = bytearray(du_lieu) + b"\x01" + b"\x00" * ((-len(du_lieu) - 2) % toc) + b"\x80" if (len(du_lieu) + 1) % toc else bytearray(du_lieu) + b"\x81"
    A = [[0] * 5 for _ in range(5)]
    for k in range(0, len(d), toc):
        for i in range(toc // 8):
            A[i % 5][i // 5] ^= int.from_bytes(d[k + 8 * i:k + 8 * i + 8], "little")
        A = _f(A)
    return b"".join(A[i % 5][i // 5].to_bytes(8, "little") for i in range(4))


assert keccak(b"").hex() == "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"
assert keccak(b"a" * 135).hex() == keccak(b"a" * 135).hex() and len(keccak(b"a" * 136)) == 32


def tu(x):
    return (x % (1 << 256)).to_bytes(32, "big")


def h(x):
    return "0x" + x.hex()


# ---------------------------------------------------------------- secp256k1: khôi phục người ký
P = 2 ** 256 - 2 ** 32 - 977
N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
G = (0x79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798, 0x483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8)


def cong(a, b):
    if a is None:
        return b
    if b is None:
        return a
    if a[0] == b[0] and (a[1] + b[1]) % P == 0:
        return None
    m = (3 * a[0] * a[0] * pow(2 * a[1], -1, P)) % P if a == b else ((b[1] - a[1]) * pow(b[0] - a[0], -1, P)) % P
    x = (m * m - a[0] - b[0]) % P
    return (x, (m * (a[0] - x) - a[1]) % P)


def nhan(k, a):
    r = None
    while k:
        if k & 1:
            r = cong(r, a)
        a = cong(a, a)
        k >>= 1
    return r


def dia_chi(diem):
    return "0x" + keccak(diem[0].to_bytes(32, "big") + diem[1].to_bytes(32, "big"))[12:].hex()


def khoi_phuc(digest, vv, r, s):
    y = pow((pow(r, 3, P) + 7) % P, (P + 1) // 4, P)
    if y % 2 != vv - 27:
        y = P - y
    z = int.from_bytes(digest, "big")
    ri = pow(r, -1, N)
    return dia_chi(cong(nhan((s * ri) % N, (r, y)), nhan((-z * ri) % N, G)))


# ---------------------------------------------------------------- 1. chữ ký PermitSingle
K = "CHU_KY"
print("CHU_KY  (PermitSingle: Alice cap cho Bob han muc 500 A)")
alice = dia_chi(nhan(0xA11CE, G))
print("dia_chi_tu_khoa_0xA11CE", alice, " khop:", alice == chuoi(K, "alice").lower())
kieu_mien = keccak(b"EIP712Domain(string name,uint256 chainId,address verifyingContract)")
kieu_ct = keccak(b"PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)")
kieu_don = keccak(b"PermitSingle(PermitDetails details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)")
print("typehash: mien", h(kieu_mien) == chuoi(K, "domain_typehash"), " chi tiet", h(kieu_ct) == chuoi(K, "details_typehash"), " don", h(kieu_don) == chuoi(K, "single_typehash"))
permit2 = int(chuoi(K, "permit2"), 16)
mien = keccak(kieu_mien + keccak(b"Permit2") + tu(doc(K, "chainid")) + tu(permit2))
print("domain_separator", h(mien), " khop:", h(mien) == chuoi(K, "domain_separator"))
bam_ct = keccak(kieu_ct + tu(int(chuoi(K, "token"), 16)) + tu(doc(K, "amount")) + tu(doc(K, "expiration")) + tu(doc(K, "nonce")))
bam = keccak(kieu_don + bam_ct + tu(int(chuoi(K, "spender"), 16)) + tu(doc(K, "sigDeadline")))
print("hash_chi_tiet", h(bam_ct))
print("struct_hash", h(bam), " khop:", h(bam) == chuoi(K, "struct_hash"))
digest = keccak(b"\x19\x01" + mien + bam)
print("digest", h(digest), " khop:", h(digest) == chuoi(K, "digest"))
vv, r, s = doc(K, "v"), int(chuoi(K, "r"), 16), int(chuoi(K, "s"), 16)
nguoi_ky = khoi_phuc(digest, vv, r, s)
print("nguoi_ky_khoi_phuc", nguoi_ky, " la_alice:", nguoi_ky == alice)
print("s_o_nua_thap:", s <= N // 2)
vs = s | ((vv - 27) << 255)
print("chu_ky_gon_vs", hex(vs), " (bit cao nhat = v - 27 =", vv - 27, ")")
print("thoi_han: expiration - now =", (doc(K, "expiration") - 1_800_000_000) // 86400, "ngay;  sigDeadline - now =", doc(K, "sigDeadline") - 1_800_000_000, "giay")

print("\nO_LUU_TRU  (PackedAllowance: nonce 48 bit | expiration 48 bit | amount 160 bit)")
o = (1 << 208) | (doc(K, "expiration") << 160) | doc(K, "amount")
print("sau_permit", hex(o))
print("giai_ma: amount", o & ((1 << 160) - 1), " expiration", (o >> 160) & ((1 << 48) - 1), " nonce", o >> 208)

# ---------------------------------------------------------------- 2. nonce không thứ tự
K = "CHUYEN_THEO_CHU_KY"
print("\nBITMAP  (nonce = tu * 256 + bit)")
bm = {}
for n in (5, 3, 263, 9):
    bm[n >> 8] = bm.get(n >> 8, 0) | (1 << (n & 255))
    print(f"nonce {n}: tu {n >> 8}, bit {n & 255}, tu sau khi bat = {bm[n >> 8]}")
print("khop:", doc(K, "bitmap_tu_0_sau_nonce_5") == 32 and doc(K, "bitmap_tu_0_sau_nonce_3") == 40 and doc(K, "bitmap_tu_1_sau_nonce_263") == 128 and doc(K, "bitmap_tu_0_cuoi") == bm[0])
kieu_chuyen = keccak(b"PermitTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)")
print("transfer_typehash khop:", h(kieu_chuyen) == chuoi(K, "transfer_typehash"))
chuoi_nc = b"PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline," + b"Lenh witness)Lenh(uint256 ma)TokenPermissions(address token,uint256 amount)"
print("chuoi_kieu_nhan_chung", chuoi_nc.decode())
print("witness_typehash khop:", h(keccak(chuoi_nc)) == chuoi(K, "witness_typehash"), " witness khop:", h(keccak(keccak(b"Lenh(uint256 ma)") + tu(42))) == chuoi(K, "witness"))

# ---------------------------------------------------------------- 3. ba chặng
K = "BA_CHANG"
print("\nBA_CHANG  (10 A -> B tren v2 -> C tren v3 -> D tren v4)")
vao = 10 * E18
b = vao * 997 * 2000 * E18 // (1000 * E18 * 1000 + vao * 997)
print("v2: B =", b, f"({b / E18:.6f})", " khop:", b == doc(K, "router_nhan_B"))
print("v2: du tru sau", 1000 * E18 + vao, 2000 * E18 - b, " khop:", 2000 * E18 - b == doc(K, "v2_du_tru_B"))


def pool_moi():
    p = v.Pool(3000, 60, Q96)
    p.nap(-6000, 6000, 100_000 * E18)
    return p


b_truoc_c = chuoi(K, "B_truoc_C") == "true"
c_truoc_d = chuoi(K, "C_truoc_D") == "true"
a0, a1 = pool_moi().swap(b_truoc_c, b)
c = -(a1 if b_truoc_c else a0)
print("v3: C =", c, f"({c / E18:.6f})", " khop:", c == doc(K, "router_nhan_C"))
a0, a1 = pool_moi().swap(c_truoc_d, c)
d = -(a1 if c_truoc_d else a0)
print("v4: D =", d, f"({d / E18:.6f})", " khop:", d == doc(K, "alice_nhan_D"))
print("ti_gia_ca_duong:", f"{d / vao:.6f}", "D cho 1 A;  ba muc phi 0,3%:", f"{0.997 ** 3:.6f}")
lenh = bytes.fromhex(chuoi(K, "commands")[2:])
print("commands", lenh.hex(), "->", [("cho phep loi, " if x & 0x80 else "") + hex(x & 0x3F) for x in lenh])

K = "PERMIT_BI_NOP_TRUOC"
lenh = bytes.fromhex(chuoi(K, "commands")[2:])
print("\nCO  commands", lenh.hex(), "->", [("cho phep loi, " if x & 0x80 else "") + hex(x & 0x3F) for x in lenh])

K = "CO_CHO_PHEP_LOI"
b2 = 2 * E18 * 997 * 2000 * E18 // (1000 * E18 * 1000 + 2 * E18 * 997)
print("doi_2_A_tren_v2", b2, " khop:", b2 == doc(K, "alice_nhan_B"))

K = "PHI_GIAO_DIEN"
print("\nPHI_GIAO_DIEN  (10 B -> C tren v3, PAY_PORTION 25 phan van, SWEEP)")
a0, a1 = pool_moi().swap(b_truoc_c, 10 * E18)
c = -(a1 if b_truoc_c else a0)
phan = c * 25 // 10000
print("C =", c, " erin", phan, " alice", c - phan, " khop:", phan == doc(K, "erin_nhan_C") and c - phan == doc(K, "alice_nhan_C"))

# ---------------------------------------------------------------- 4. di chuyển vị thế
K = "DI_CHUYEN"
print("\nDI_CHUYEN  (v3 [-600, 600) -> v4 [-1200, 1200), gia 1)")


def L_tu_luong(s, sa, sb, x, y):
    l0 = v.mul_div(x, v.mul_div(s, sb, Q96), sb - s)
    l1 = v.mul_div(y, Q96, s - sa)
    return min(l0, l1)


sa, sb = v.get_sqrt_ratio_at_tick(-600), v.get_sqrt_ratio_at_tick(600)
L3 = L_tu_luong(Q96, sa, sb, 100 * E18, 100 * E18)
print("v3_L", L3, " khop:", L3 == doc(K, "v3_thanh_khoan"))
x = v.get_amount0_delta(Q96, sb, L3, False)
y = v.get_amount1_delta(sa, Q96, L3, False)
print("rut_tu_v3", x, y)
sa4, sb4 = v.get_sqrt_ratio_at_tick(-1200), v.get_sqrt_ratio_at_tick(1200)
L4 = L_tu_luong(Q96, sa4, sb4, x, y)
print("v4_L", L4, " khop:", L4 == doc(K, "v4_thanh_khoan"))
can0, can1 = v.get_amount0_delta(Q96, sb4, L4, True), v.get_amount1_delta(sa4, Q96, L4, True)
print("v4_can", can0, can1, " du", x - can0, y - can1, " khop:", sorted((x - can0, y - can1)) == sorted((doc(K, "alice_nhan_lai_B"), doc(K, "alice_nhan_lai_C"))))

print("\nKICH_CO  (ma chay, byte; gioi han EIP-170 la 24576)")
for ten in ("UniversalRouter", "Permit2"):
    ma = json.load(open(f"out/{ten}.sol/{ten}.json"))["deployedBytecode"]["object"]
    print(f"{ten} {(len(ma) - 2) // 2}")
print("gas_ba_chang", doc("GAS", "gas_ba_chang"))

print("\nNGUOI_NHAN_KHONG  (to = address(0) trong permitTransferFrom)")
print("bob_nhan", doc("NGUOI_NHAN_KHONG", "bob_nhan"), " dia_chi_0_nhan", doc("NGUOI_NHAN_KHONG", "dia_chi_0_nhan"))
