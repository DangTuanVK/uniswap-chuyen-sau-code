"""Phụ lục C: số dấu phẩy tĩnh (Q-format) và phép nhân chia hai từ.

Chạy từ thư mục code/:
    python plc/so_co_dinh.py > plc/ket-qua/so-co-dinh.txt

Phần 3 chạy đúng các bước của FullMath.mulDiv (v3-core, v4-core) nhưng với từ 8 bit thay cho
256 bit, để mọi con số tính tay được. Hàm mul_div nhận độ rộng từ W làm tham số; với W = 256
hàm cho cùng kết quả với phép chia số nguyên lớn của Python (kiểm ở cuối tệp).
"""
import math
import random
from fractions import Fraction

print("1. CAC DANG Q DUNG TRONG UNISWAP")
dang = [("UQ112x112", 112, 112, 224, "v2: price0CumulativeLast"),
        ("Q64.96", 64, 96, 160, "v3, v4: sqrtPriceX96"),
        ("Q128.128", 128, 128, 256, "v3, v4: feeGrowthGlobal0X128"),
        ("Q128 (ratio trong getSqrtRatioAtTick)", 128, 128, 256, "v3, v4: bien ratio")]
for ten, m, n, rong, noi in dang[:3]:
    print(f"{ten}: {m} bit nguyen, {n} bit thap phan, kieu uint{rong}; buoc 2^-{n} = {float(Fraction(1, 2**n)):.3e}; "
          f"gia tri lon nhat ~ 2^{m} = {float(2**m):.3e}; {noi}")

print()
print("2. VI DU MA HOA")
# v2: gia = reserve1 / reserve0 dang UQ112x112
r0, r1 = 1000 * 10**18, 2000 * 10**18
uq = (r1 * 2**112) // r0
print("v2  reserve0 = 1000e18, reserve1 = 2000e18")
print("    UQ112x112.encode(reserve1).uqdiv(reserve0) =", uq, "= 2 * 2^112:", uq == 2 * 2**112)
r0, r1 = 3 * 10**18, 1 * 10**18
uq = (r1 * 2**112) // r0
print("v2  reserve0 = 3e18, reserve1 = 1e18")
print("    ma hoa =", uq)
print("    gia tri thuc cua ma =", f"{uq / 2**112:.40f}")
print("    sai so so voi 1/3  =", f"{float(Fraction(1, 3) - Fraction(uq, 2**112)):.3e}", "(nho hon 2^-112 =", f"{2.0**-112:.3e})")
# v3: can gia Q64.96
print("v3  gia P = 1      -> sqrtPriceX96 =", 2**96)
P = Fraction(2000 * 10**6, 10**18)  # 2000 USDC (6 chu so) cho 1 WETH (18 chu so), token0 = WETH
s = math.isqrt(P.numerator * 2**192 // P.denominator)
print("v3  gia P = 2000e6/1e18 (USDC tho tren WETH tho) -> sqrtPriceX96 =", s)
print("    doc nguoc: (s/2^96)^2 * 1e12 =", f"{(s / 2**96) ** 2 * 1e12:.6f}", "USDC cho 1 WETH")
# phi tich luy Q128
phi, L = 3 * 10**15, 1000 * 10**18
fg = phi * 2**128 // L
print("v3  phi 0,003e18 tren thanh khoan L = 1000e18 -> feeGrowthGlobalX128 tang", fg)
print("    vi the co L = 10e18 nhan lai floor(fg * L / 2^128) =", fg * (10 * 10**18) // 2**128, "(dung ra la 3e13 =", 3 * 10**13, ")")

print()
print("3. LAM TRON")
a, b, d = 7, 10, 3
print(f"{a}*{b}/{d}: lam tron xuong = {a*b//d}, lam tron len = {-(-a*b//d)}; chenh nhau dung 1 don vi khi phep chia co du")
print("quy tac: luong pool TRA cho nguoi dung lam tron xuong, luong pool THU lam tron len")

print()
print("4. MULDIV VOI TU 8 BIT")


def mul_div(a, b, d, W, in_buoc=False):
    """floor(a*b/d) chỉ bằng các phép toán trên từ W bit, theo đúng các bước của FullMath.mulDiv."""
    M = 1 << W
    p = lambda *x: print(*x) if in_buoc else None
    prod0 = (a * b) % M                       # mul(a, b): W bit thấp của tích
    mm = (a * b) % (M - 1)                    # mulmod(a, b, not(0))
    prod1 = (mm - prod0 - (1 if mm < prod0 else 0)) % M   # W bit cao, suy từ hai số dư
    p(f"prod0 = a*b mod 2^{W} = {prod0};  mm = a*b mod (2^{W}-1) = {mm};  prod1 = mm - prod0 - muon = {prod1}")
    assert prod1 * M + prod0 == a * b
    if prod1 == 0:
        p("prod1 = 0: tich vua mot tu, chia thang")
        return prod0 // d
    assert d > prod1, "ket qua tran mot tu"
    du = (a * b) % d                          # mulmod(a, b, d)
    prod1 = (prod1 - (1 if du > prod0 else 0)) % M
    prod0 = (prod0 - du) % M
    p(f"du = a*b mod d = {du};  sau khi tru du: prod1 = {prod1}, prod0 = {prod0}  (tich moi = {prod1 * M + prod0}, chia het cho d)")
    twos = (-d) % M & d                       # lũy thừa 2 lớn nhất chia hết d
    d //= twos
    prod0 //= twos
    lat = ((-twos) % M) // twos + 1           # 2^W / twos
    prod0 = (prod0 | (prod1 * lat)) % M
    p(f"twos = {twos};  d le = {d};  prod0 sau khi don bit cua prod1 xuong = {prod0}")
    inv = (3 * d) ^ 2                         # đúng 4 bit thấp
    p(f"nghich dao khoi dau (3d xor 2) mod 2^{W} = {inv % M};  d*inv mod 16 = {(d * inv) % 16}")
    bit = 4
    while bit < W:
        inv = (inv * (2 - d * inv)) % M       # mỗi bước Newton nhân đôi số bit đúng
        bit *= 2
        p(f"buoc Newton: inv = {inv};  d*inv mod 2^{min(bit, W)} = {(d * inv) % (1 << min(bit, W))}")
    kq = (prod0 * inv) % M
    p(f"ket qua = prod0 * inv mod 2^{W} = {kq}")
    return kq


a, b, d, W = 200, 150, 236, 8
print(f"a = {a}, b = {b}, d = {d}, tu {W} bit; tich that = {a*b} = {a*b // 256}*256 + {a*b % 256}")
kq = mul_div(a, b, d, W, in_buoc=True)
print("doi chieu: floor(a*b/d) =", a * b // d, "khop:", kq == a * b // d)

# kiểm toàn bộ không gian 8 bit và ngẫu nhiên ở 256 bit
dem = 0
for a in range(256):
    for b in range(256):
        for d in (1, 2, 3, 7, 76, 100, 128, 236, 255):
            if a * b // d < 256:
                assert mul_div(a, b, d, 8) == a * b // d
                dem += 1
print("kiem vet can 8 bit:", dem, "bo (a, b, d) co ket qua vua mot tu, tat ca khop")
rnd = random.Random(2026)
dem = 0
while dem < 20000:
    a, b, d = rnd.getrandbits(256), rnd.getrandbits(256), rnd.getrandbits(256) | 1 << rnd.randrange(256)
    if a * b // d < 2**256:
        assert mul_div(a, b, d, 256) == a * b // d
        dem += 1
print("kiem ngau nhien 256 bit:", dem, "bo, tat ca khop (hat giong 2026)")
