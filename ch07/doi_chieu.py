"""Tính lại các con số của chương 7 bằng bản Python của pool và so với PoolManager thật.

Đọc ch07/ket-qua/pool-v4.txt (do `forge test` in ra). Chạy từ thư mục code/:

    python ch07/doi_chieu.py > ch07/ket-qua/doi-chieu.txt

Vòng lặp swap của v4 giống v3 trừ cách tính phí giao thức; hàm swap_v4 ở dưới chép lại vòng lặp
của Pool.swap (v4-core/src/libraries/Pool.sol) trên trạng thái của thuvien/v3toan.py.
"""
import re, sys
sys.path.insert(0, "thuvien")
import v3toan as v
from v3toan import Q96, Q128, MAX256

E18 = 10 ** 18
NHAT_KY = open("ch07/ket-qua/pool-v4.txt", encoding="utf8").read()
VT = (("alice", 0, 27720, 2000), ("bob", 13800, 13920, 10000), ("carol", 13200, 13800, 3000))


def khoi(ten):
    return NHAT_KY.split("\n  " + ten + "\n", 1)[1].split("[PASS]", 1)[0]


def doc(ten_khoi, ten, lan=-1):
    return int(re.findall(r"\b" + ten + r" (-?\d+)", khoi(ten_khoi))[lan])


def phi_vt(ten_khoi, ten, k, lan=-1):
    m = re.findall(r"v4_" + ten + r"_phi0 (-?\d+) phi1 (-?\d+)", khoi(ten_khoi))[lan]
    return int(m[k])


def dung(phi=3000, ds=VT):
    p = v.PoolViThe(phi, 60, 2 * Q96)
    for ten, a, b, L in ds:
        p.sua(ten, a, b, L * E18)
    return p


def swap_v4(p, zero_for_one, luong, lp_fee, phi_gt=0, gioi_han=None, nhat_ky=None):
    """Pool.swap của v4. luong < 0: lượng vào cho trước (quy ước của v4). Trả về (delta0, delta1, phí giao thức)."""
    if gioi_han is None:
        gioi_han = v.MIN_SQRT_RATIO + 1 if zero_for_one else v.MAX_SQRT_RATIO - 1
    swap_fee = lp_fee if phi_gt == 0 else phi_gt + lp_fee - phi_gt * lp_fee // 10 ** 6
    con_lai, tinh, ve_gt = luong, 0, 0
    s, tick, L = p.s, p.tick, p.L
    fg = p.fg0 if zero_for_one else p.fg1
    while con_lai != 0 and s != gioi_han:
        dau = s
        ke, init = p.bitmap.ke_tiep(tick, zero_for_one)
        ke = max(v.MIN_TICK, min(v.MAX_TICK, ke))
        s_ke = v.get_sqrt_ratio_at_tick(ke)
        dich = gioi_han if (s_ke < gioi_han if zero_for_one else s_ke > gioi_han) else s_ke
        # compute_swap_step của v3toan nhận lượng dương cho "vào cho trước"
        s, vao, ra, phi = v.compute_swap_step(s, dich, L, -con_lai, swap_fee)
        if luong > 0:
            con_lai -= ra
            tinh -= vao + phi
        else:
            con_lai += vao + phi
            tinh += ra
        if phi_gt > 0:
            d = phi if swap_fee == phi_gt else (vao + phi) * phi_gt // 10 ** 6
            phi -= d
            ve_gt += d
        if L > 0:
            fg = (fg + phi * Q128 // L) & MAX256
        if nhat_ky is not None:
            nhat_ky.append(dict(tick_ke=ke, L=L, vao=vao, phi=phi, ra=ra))
        if s == s_ke:
            if init:
                p.qua_tick(ke, fg if zero_for_one else p.fg0, p.fg1 if zero_for_one else fg)
                L += -p.net[ke] if zero_for_one else p.net[ke]
            tick = ke - 1 if zero_for_one else ke
        elif s != dau:
            tick = v.get_tick_at_sqrt_ratio(s)
    p.s, p.tick, p.L = s, tick, L
    if zero_for_one:
        p.fg0 = fg
    else:
        p.fg1 = fg
    da_dung = luong - con_lai
    if zero_for_one != (luong < 0):
        return tinh, da_dung, ve_gt
    return da_dung, tinh, ve_gt


def tp(x, n=6):
    return f"{x / E18:.{n}f}"


print("DOI_100  (cung lenh doi 100 A tren v3 va v4)")
p = dung()
d0, d1, _ = swap_v4(p, True, -100 * E18, 3000)
print("python_v4: delta0", d0, "delta1", d1, " khop_v4:", d0 == doc("DOI_100", "v4_delta0") and d1 == doc("DOI_100", "v4_delta1"))
print("v4_bang_v3:", all(doc("DOI_100", "v4_" + k) == doc("DOI_100", "v3_" + k) for k in ("sqrtPriceX96", "tick", "liquidity", "fg0")),
      " luong_ra:", doc("DOI_100", "v4_delta1") == -doc("DOI_100", "v3_amount1"))
ok = True
for ten, a, b, _ in VT:
    vt = p.sua(ten, a, b, 0)
    ok &= vt["no"][0] == phi_vt("DOI_100", ten, 0)
    print(f"phi {ten:>6}: {vt['no'][0]} ({tp(vt['no'][0])})")
print("khop_v4_phi_vi_the:", ok)

print("\nBA_KIEU_LENH")
p = dung()
d0, d1, _ = swap_v4(p, True, 50 * E18, 3000)
print("ra_co_dinh: delta0", d0, "delta1", d1, " khop_v4:", d0 == doc("BA_KIEU_LENH", "v4_ra_co_dinh_delta0"),
      " khop_v3:", -d0 == doc("BA_KIEU_LENH", "v3_ra_co_dinh_amount0"))
p = dung()
gh = v.get_sqrt_ratio_at_tick(13800)
d0, d1, _ = swap_v4(p, True, -100 * E18, 3000, gioi_han=gh)
print("gioi_han_13800: sqrt", gh, " khop_v4:", gh == doc("BA_KIEU_LENH", "sqrt_gia_tick_13800"))
print("gioi_han: delta0", d0, "delta1", d1, "tick", p.tick, "L", p.L // E18, " khop_v4:",
      d0 == doc("BA_KIEU_LENH", "v4_gioi_han_delta0") and d1 == doc("BA_KIEU_LENH", "v4_gioi_han_delta1"))
p = dung()
d0, d1, _ = swap_v4(p, True, -5000 * E18, 3000)
print("vuot: delta0", d0, "delta1", d1, "tick", p.tick, " khop_v4:",
      d0 == doc("BA_KIEU_LENH", "v4_vuot_delta0") and d1 == doc("BA_KIEU_LENH", "v4_vuot_delta1"))

print("\nPHI_GIAO_THUC  (500 phan trieu moi chieu, phi LP 3000)")
print("slot0.protocolFee = 500 + 500 * 4096 =", 500 + 500 * 4096)
sf = 500 + 3000 - 500 * 3000 // 10 ** 6
print("swapFee = 500 + 3000 - floor(500 * 3000 / 10^6) =", sf)
p = dung()
nk = []
d0, d1, gt = swap_v4(p, True, -100 * E18, 3000, phi_gt=500, nhat_ky=nk)
print("buoc  tick_ke      L   vao_chua_phi          phi_LP              ")
for i, b in enumerate(nk, 1):
    print(f"{i:>4}  {b['tick_ke']:>7}  {b['L'] // E18:>5}  {b['vao']:>20}  {b['phi']:>20}")
print("delta1", d1, f"({tp(d1)})", " khop_v4:", d1 == doc("PHI_GIAO_THUC", "delta1"))
print("phi_giao_thuc", gt, " khop_v4:", gt == doc("PHI_GIAO_THUC", "protocolFeesAccrued_A"))
print("fg0", p.fg0, " khop_v4:", p.fg0 == doc("PHI_GIAO_THUC", "sau_fg0"), " tick", p.tick)
ok, tong = True, 0
for ten, a, b, _ in VT:
    vt = p.sua(ten, a, b, 0)
    ok &= vt["no"][0] == phi_vt("PHI_GIAO_THUC", ten, 0)
    tong += vt["no"][0]
    print(f"phi {ten:>6}: {vt['no'][0]} ({tp(vt['no'][0])})")
print("khop_v4_phi_vi_the:", ok, " tong_phi_LP", tp(tong), " tong_phi_LP_khi_khong_co_phi_giao_thuc 0.300000")
khong = 386504464852413859554
print("luong_ra_giam", khong - d1, f"({tp(khong - d1)} B, {(khong - d1) / khong * 100:.4f}%)")

print("\nPHI_DONG  (mot vi the L = 2000 tren [0, 27720])")
for phi in (0, 3000, 10000):
    p = dung(ds=(("alice", 0, 27720, 2000),))
    _, d1, _ = swap_v4(p, True, -100 * E18, phi)
    print(f"phi {phi:>5}: delta1 {d1} ({tp(d1)})  khop_v4:", d1 == doc("PHI_DONG", f"phi_{phi}_delta1"))

print("\nDONATE  (1 A va 2 B tai tick 13863, L = 12000)")
t0, t1 = E18 * Q128 // (12000 * E18), 2 * E18 * Q128 // (12000 * E18)
print("fg0_tang", t0, " khop_v4:", t0 == doc("DONATE", "sau_tang_fg0"), "  fg1_tang", t1, " khop_v4:", t1 == doc("DONATE", "sau_tang_fg1"))
for ten, L in (("alice", 2000), ("bob", 10000)):
    a, b = v.mul_div(t0, L * E18, Q128), v.mul_div(t1, L * E18, Q128)
    print(f"{ten}: {a} A, {b} B  khop_v4:", a == phi_vt("DONATE", ten, 0, 0) and b == phi_vt("DONATE", ten, 1, 0))
t = 5 * E18 * Q128 // (5000 * E18)
print("5 B tai mep 13800 (tick 13799, L = 5000): alice", v.mul_div(t, 2000 * E18, Q128), "carol", v.mul_div(t, 3000 * E18, Q128),
      " khop_v4:", v.mul_div(t, 2000 * E18, Q128) == phi_vt("DONATE", "alice", 1) and v.mul_div(t, 3000 * E18, Q128) == phi_vt("DONATE", "carol", 1))

print("\nGIOI_HAN_THANH_KHOAN_MOI_TICK  (khoang cach tick 60)")
n3 = (887272 // 60) * 2 + 1
n4 = 887272 // 60 - (-887272 // 60) + 1
m3, m4 = (2 ** 128 - 1) // n3, (2 ** 128 - 1) // n4
print("v3: so tick", n3, " toi da", m3, " khop:", m3 == doc("KIEM_TRA", "v3_toi_da_moi_tick"))
print("v4: so tick", n4, " toi da", m4, " khop:", m4 == doc("KIEM_TRA", "v4_toi_da_moi_tick"))
print("v4 dem them tick", -(887272 // 60 + 1) * 60, " nam ngoai MIN_TICK = -887272")

print("\nGAS  (so cua chuoi thu)")
print("doi_100_qua_hai_tick: v4", doc("GAS_V4", "v4_gas_doi_100"), " v3", doc("GAS_V3", "v3_gas_doi_100"))
