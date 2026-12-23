"""Đối chiếu kết quả của các thư viện số học v3-core với phép tính chính xác bằng số nguyên lớn.

Đọc ch03/ket-qua/toan-v3.txt (do `forge test` in ra) và mã nguồn TickMath.sol. Chạy từ thư mục code/:

    python ch03/doi_chieu.py > ch03/ket-qua/doi-chieu.txt
"""
import re
from fractions import Fraction as F
from math import isqrt

Q96, Q128 = 1 << 96, 1 << 128
NHAT_KY = open("ch03/ket-qua/toan-v3.txt", encoding="utf8").read()
NGUON = open("../code-uniswap/v3-core/contracts/libraries/TickMath.sol", encoding="utf8").read()

# ---- 1. Các hằng số của getSqrtRatioAtTick ---------------------------------------------
# Dòng dạng: if (absTick & 0x2 != 0) ratio = (ratio * 0x... ) >> 128;  (hằng đầu nằm trong toán tử ba ngôi)
hang = {1: int(re.search(r"absTick & 0x1 != 0 \? (0x[0-9a-f]+)", NGUON).group(1), 16)}
for m in re.finditer(r"absTick & (0x[0-9a-f]+) != 0\) ratio = \(ratio \* (0x[0-9a-f]+)\) >> 128", NGUON):
    hang[int(m.group(1), 16)] = int(m.group(2), 16)

def can_chinh_xac(tick, len_=False):
    """floor (hoặc ceil) của sqrt(1.0001^tick) * 2^nbit, tính bằng số nguyên."""
    def tinh(nbit):
        tu, mau = (10001 ** tick, 10000 ** tick) if tick >= 0 else (10000 ** -tick, 10001 ** -tick)
        x2 = (tu << (2 * nbit)) // mau
        r = isqrt(x2)
        return r, (r * r != x2 or (tu << (2 * nbit)) % mau != 0)
    return tinh

print("HANG_SO  (hang[2^i] so voi 2^128 / 1.0001^(2^i / 2); sai lech tinh bang don vi cuoi cua Q128.128)")
print("bit  hang_trong_ma_nguon                 sai_lech_so_voi_gia_tri_dung")
for bit in sorted(hang):
    dung, _ = can_chinh_xac(-bit)(128)
    print(f"{bit:6d}  0x{hang[bit]:032x}  {hang[bit] - dung:+d}")
print("so_hang", len(hang))

def get_sqrt_ratio_at_tick(tick):
    """Chép lại thuật toán của TickMath.getSqrtRatioAtTick bằng Python, dùng hằng số đọc từ mã nguồn."""
    a = abs(tick)
    ratio = hang[1] if a & 1 else Q128
    for bit in sorted(hang)[1:]:
        if a & bit:
            ratio = (ratio * hang[bit]) >> 128
    if tick > 0:
        ratio = ((1 << 256) - 1) // ratio
    return (ratio >> 32) + (1 if ratio % (1 << 32) else 0)

# ---- 2. Giá tại một lưới tick ----------------------------------------------------------
print()
print("TICK_SANG_GIA  (hop dong so voi Python va so voi gia tri chinh xac)")
print("tick      hop_dong == python   hop_dong - ceil(chinh_xac)   sai_lech_tuong_doi")
for m in re.finditer(r"TICK (-?\d+) (\d+) (\d+)", NHAT_KY):
    tick, hd = int(m.group(1)), int(m.group(2))
    san, le = can_chinh_xac(tick)(96)
    tran = san + (1 if le else 0)
    print(f"{tick:8d}  {str(hd == get_sqrt_ratio_at_tick(tick)):5}  {hd - tran:+6d}  {float(F(hd - tran, tran)):+.3e}")

# ---- 3. Chạy tay tick 13863 = 0b11011000100111 ------------------------------------------
print()
print("CHAY_TAY  tick = 13863")
a, ratio = 13863, None
print("nhi_phan", bin(a), "cac_bit_bat", [b for b in sorted(hang) if a & b])
ratio = hang[1] if a & 1 else Q128
for bit in sorted(hang)[1:]:
    if a & bit:
        ratio = (ratio * hang[bit]) >> 128
print("ratio_Q128_cho_tick_am", ratio, "=", f"{ratio / Q128:.12f}")
ratio = ((1 << 256) - 1) // ratio
print("sau_nghich_dao", ratio, "=", f"{ratio / Q128:.12f}")
print("sqrtPriceX96", (ratio >> 32) + (1 if ratio % (1 << 32) else 0))
print("gia = 1.0001^13863 =", f"{1.0001 ** 13863:.9f}", " gia_tick_ke =", f"{1.0001 ** 13864:.9f}")

# ---- 4. mulDiv -------------------------------------------------------------------------
print()
print("MULDIV  (hop dong so voi a*b//d cua Python)")
for i, m in enumerate(re.finditer(r"MULDIV (\d+) (\d+) (\d+) (\d+) (\d+)", NHAT_KY), 1):
    a, b, d, xuong, len_ = (int(v) for v in m.groups())
    print(f"truong_hop_{i}: so_bit_cua_tich={(a * b).bit_length():3d}  xuong_khop={xuong == a * b // d}  len_khop={len_ == -(-a * b // d)}  du={a * b % d != 0}")

# ---- 5. Ví dụ xuyên suốt ---------------------------------------------------------------
print()
print("VI_DU  (gia 4, L = 2000, khoang gia [1, 16]; token 18 chu so thap phan)")
E18 = 10 ** 18
L, sP, sA, sB = 2000 * E18, 2 * Q96, 1 * Q96, 4 * Q96
x = F(L * Q96 * (sB - sP), sB * sP)
y = F(L * (sP - sA), Q96)
print("amount0_chinh_xac", x, " amount1_chinh_xac", y)
print("v2_can_cho_cung_L: x =", F(L * Q96, sP), " y =", F(L * sP, Q96))
sQ = -(-(L * Q96 * sP) // (L * Q96 + 100 * E18 * sP))
print("sqrt_gia_moi = ceil(L*Q96*sP / (L*Q96 + dx*sP)) =", sQ)
print("sqrt_gia_moi / Q96 =", f"{sQ / Q96:.15f}", " (4000/2200 =", f"{4000 / 2200:.15f})")
print("token1_ra = floor(L*(sP - sQ)/Q96) =", L * (sP - sQ) // Q96)
print("token1_ra_theo_v2_khong_phi = floor(4000*100/1100 * 1e18) =", 4000 * 100 * E18 // 1100)
print("gia_moi =", f"{(sQ / Q96) ** 2:.9f}")
kq = dict(re.findall(r"^\s*(\w+) (\d+)$", NHAT_KY, re.M))
print("khop_hop_dong", int(kq["sqrt_gia_moi"]) == sQ, int(kq["token1_ra_xuong"]) == L * (sP - sQ) // Q96)
tB = int(kq["sqrt_tick_27726"])
print("amount0_voi_mep_tick_27726 =", -(-(-(-(L * Q96 * (tB - sP)) // tB)) // sP), " hop_dong =", kq["amount0_tick_len"])
print("gia_tai_tick_27726 =", f"{1.0001 ** 27726:.9f}")

# ---- 6. Làm tròn -----------------------------------------------------------------------
print()
print("LAM_TRON  (giua tick 0 va tick 1)")
a, b = get_sqrt_ratio_at_tick(0), get_sqrt_ratio_at_tick(1)
print("L        amount0_chinh_xac  amount1_chinh_xac")
for Lnho in (1000, 10000, 100000, 1000000):
    print(f"{Lnho:8d}  {float(F(Lnho * Q96 * (b - a), b * a)):.6f}  {float(F(Lnho * (b - a), Q96)):.6f}")

# ---- 7. Hằng số của các bảng: làm tròn gần nhất? ----------------------------------------
print()
print("HANG_SO_LAM_TRON  (so voi gia tri dung lam tron toi so nguyen gan nhat)")
gan = 0
for bit in sorted(hang):
    r4, _ = can_chinh_xac(-bit)(130)          # thêm 2 bit để làm tròn
    gan_nhat = (r4 + 2) >> 2
    gan += hang[bit] == gan_nhat
print("so_hang_bang_gia_tri_lam_tron_gan_nhat", gan, "/", len(hang))

# ---- 8. Chiều ngược: getTickAtSqrtRatio ------------------------------------------------
import math
print()
print("GIA_SANG_TICK  (cac hang so cua getTickAtSqrtRatio)")
K = int(re.search(r"log_2 \* (\d+);", NGUON).group(1))
THAP = int(re.search(r"log_sqrt10001 - (\d+)\)", NGUON).group(1))
CAO = int(re.search(r"log_sqrt10001 \+ (\d+)\)", NGUON).group(1))
print("K / 2^64 =", f"{K / 2**64:.9f}", "  1/log2(sqrt(1.0001)) =", f"{1 / math.log2(math.sqrt(1.0001)):.9f}")
print("bien_duoi / 2^128 =", f"{THAP / 2**128:.9f}", "  bien_tren / 2^128 =", f"{CAO / 2**128:.9f}")
print("sai_so_cua_log2_voi_14_bit_le * K/2^64 =", f"{2**-14 * K / 2**64:.6f}")

def get_tick_at_sqrt_ratio(s, in_ra=False):
    ratio = s << 32
    msb = ratio.bit_length() - 1
    r = ratio >> (msb - 127) if msb >= 128 else ratio << (127 - msb)
    log_2 = (msb - 128) << 64
    for i in range(63, 49, -1):
        r = (r * r) >> 127
        f = r >> 128
        log_2 |= f << i
        r >>= f
    log_sqrt = log_2 * K
    thap, cao = (log_sqrt - THAP) >> 128, (log_sqrt + CAO) >> 128
    if in_ra:
        print("msb", msb, " log_2/2^64 =", f"{log_2 / 2**64:.9f}", " log_sqrt10001/2^128 =", f"{log_sqrt / 2**128:.6f}", " tickLow", thap, " tickHi", cao)
    return thap if thap == cao else (cao if get_sqrt_ratio_at_tick(cao) <= s else thap)

print("chay_tay_voi_sqrtPriceX96 = 2 * 2^96:")
print("tick =", get_tick_at_sqrt_ratio(2 * Q96, True))
print("chay_tay_voi_gia_moi_cua_vi_du:")
print("tick =", get_tick_at_sqrt_ratio(sQ, True), " hop_dong =", re.search(r"tick_moi (-?\d+)", NHAT_KY).group(1))
khop = all(get_tick_at_sqrt_ratio(get_sqrt_ratio_at_tick(int(m.group(1)))) == int(m.group(2)) for m in re.finditer(r"NGUOC (-?\d+) (-?\d+)", NHAT_KY))
print("python_khop_hop_dong_tren_luoi_tick", khop)
# tỉ lệ số lần tickLow khác tickHi (phải gọi thêm getSqrtRatioAtTick), trên 20000 giá ngẫu nhiên
import random
rnd = random.Random(2026)
khac = 0
for _ in range(20000):
    t = rnd.randint(-100000, 100000)
    lo, hi = get_sqrt_ratio_at_tick(t), get_sqrt_ratio_at_tick(t + 1)
    sx = rnd.randrange(lo, hi)
    ratio = sx << 32; msb = ratio.bit_length() - 1
    r = ratio >> (msb - 127) if msb >= 128 else ratio << (127 - msb)
    l2 = (msb - 128) << 64
    for i in range(63, 49, -1):
        r = (r * r) >> 127; f = r >> 128; l2 |= f << i; r >>= f
    khac += ((l2 * K - THAP) >> 128) != ((l2 * K + CAO) >> 128)
    assert get_tick_at_sqrt_ratio(sx) == t
print("ti_le_tickLow_khac_tickHi_tren_20000_gia_ngau_nhien =", f"{khac / 20000:.4f}")

# ---- 9. mulDiv thu nhỏ: từ máy 8 bit thay cho 256 bit ------------------------------------
print()
print("MULDIV_8BIT  (a = 200, b = 150, mau = 201; tu may W = 2^8)")
W = 256
a8, b8, d8 = 200, 150, 201
mm = (a8 * b8) % (W - 1); prod0 = (a8 * b8) % W; prod1 = (mm - prod0 - (1 if mm < prod0 else 0)) % W
print("a*b =", a8 * b8, " mm = a*b mod 255 =", mm, " prod0 =", prod0, " prod1 =", prod1, " kiem:", prod1 * W + prod0)
du = (a8 * b8) % d8
prod1 -= 1 if du > prod0 else 0; prod0 = (prod0 - du) % W
print("du =", du, " sau_khi_tru_du: prod1 =", prod1, " prod0 =", prod0, " gia_tri =", prod1 * W + prod0)
twos = (-d8) & d8
print("twos =", twos)
inv = ((3 * d8) ^ 2) % W
print("hat_giong =", inv, " mau*hat_giong mod 16 =", (d8 * inv) % 16)
for buoc in range(2):
    inv = (inv * (2 - d8 * inv)) % W
    print("sau_buoc", buoc + 1, "inv =", inv, " mau*inv mod 256 =", (d8 * inv) % W)
print("ket_qua = prod0*inv mod 256 =", (prod0 * inv) % W, " a*b//mau =", a8 * b8 // d8)

# ---- 10. Hiệu quả vốn theo bề rộng khoảng giá --------------------------------------------
print()
print("HIEU_QUA_VON  (gia hien tai P = 4, L = 2000; so sanh voi pool v2 can 1000 A + 4000 B = 8000 tinh theo B)")
print("khoang_gia                 token0      token1   gia_tri_theo_B  ti_le_so_voi_v2")
sp = 2.0
for ten, pa, pb in (("[3.96, 4.04] (+-1%)", 3.96, 4.04), ("[3.6, 4.4] (+-10%)", 3.6, 4.4), ("[2, 8]", 2, 8), ("[1, 16]", 1, 16), ("[0.25, 64]", 0.25, 64), ("[0.01, 1600]", 0.01, 1600)):
    x0 = 2000 * (1 / sp - 1 / math.sqrt(pb)); y0 = 2000 * (sp - math.sqrt(pa)); v = y0 + 4 * x0
    print(f"{ten:24s} {x0:10.4f} {y0:11.4f} {v:14.4f} {8000 / v:12.2f}")

# ---- 11. Số liệu cho các bài toán -----------------------------------------------------------
print()
print("BAI_TOAN")
# Bài 1: 1 ETH và USDC quanh giá 2000, khoảng [1500, 2500]
P, pa, pb = 2000.0, 1500.0, 2500.0
Lx = 1 / (1 / math.sqrt(P) - 1 / math.sqrt(pb))
print("bai1: L =", f"{Lx:.6f}", " USDC_can =", f"{Lx * (math.sqrt(P) - math.sqrt(pa)):.4f}", " v2_can_L:", f"x={Lx / math.sqrt(P):.4f} y={Lx * math.sqrt(P):.2f}")
print("bai1: gia_roi_xuong_1500: ETH =", f"{Lx * (1 / math.sqrt(pa) - 1 / math.sqrt(pb)):.6f}", " gia_len_2500: USDC =", f"{Lx * (math.sqrt(pb) - math.sqrt(pa)):.4f}")
# Bài 4: tick của giá 2000 USDC/ETH khi token0 = USDC (6 chữ số), token1 = WETH (18)
p_tho = 1e18 / (2000 * 1e6)
t = math.floor(math.log(p_tho) / math.log(1.0001))
print("bai4: P_tho =", p_tho, " tick =", t, " tick_chia_het_60 duoi/tren =", t // 60 * 60, t // 60 * 60 + 60)
for tt in (t // 60 * 60, t // 60 * 60 + 60):
    print("   tick", tt, " gia_ETH =", f"{1e12 / 1.0001 ** tt:.4f}", " sqrtPriceX96 =", get_sqrt_ratio_at_tick(tt))
print("bang_tick:", [(i, f"{1.0001 ** i:.6f}") for i in (1, 10, 100, 1000, 6932, 10000, 23028, 100000)])
print("log_1.0001(2) =", f"{math.log(2) / math.log(1.0001):.3f}", " log_1.0001(10) =", f"{math.log(10) / math.log(1.0001):.3f}", " 1.0001^887272 = 2^", f"{887272 * math.log2(1.0001):.6f}")
