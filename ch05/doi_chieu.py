"""Tính lại các con số của chương 5 bằng bản Python của pool v3 và so với kết quả của pool thật.

Đọc ch05/ket-qua/vi-the-v3.txt (do `forge test` in ra). Chạy từ thư mục code/:

    python ch05/doi_chieu.py > ch05/ket-qua/doi-chieu.txt
"""
import re, sys
from fractions import Fraction
sys.path.insert(0, "thuvien")
import v3toan as v
from v3toan import Q96, Q128, MAX256

E18 = 10 ** 18
NHAT_KY = open("ch05/ket-qua/vi-the-v3.txt", encoding="utf8").read()
VT = (("alice", 0, 27720, 2000), ("bob", 13800, 13920, 10000), ("carol", 13200, 13800, 3000))


def khoi(ten):
    return NHAT_KY.split("\n  " + ten + "\n", 1)[1].split("[PASS]", 1)[0]


def doc(ten_khoi, ten, lan=-1):
    return int(re.findall(r"\b" + ten + r" (-?\d+)", khoi(ten_khoi))[lan])


def dung():
    p = v.PoolViThe(3000, 60, 2 * Q96)
    for ten, a, b, L in VT:
        p.sua(ten, a, b, L * E18)
    return p


def tp(x, n=6):  # số nguyên 18 chữ số thập phân -> chuỗi
    return f"{x / E18:.{n}f}"


def in_buoc(nk):
    print("buoc  tick_ke      L   phi                   phi/L*1e18")
    for i, b in enumerate(nk, 1):
        print(f"{i:>4}  {b['tick_ke']:>7}  {b['L'] // E18:>5}   {b['phi']:>20}  {b['phi'] * E18 / b['L'] if b['L'] else 0:.6f}")


def so_vi_the(p, ten_khoi, ds=VT, lan=-1):
    ok = True
    for ten, a, b, _ in ds:
        vt = p.sua(ten, a, b, 0)
        for k in (0, 1):
            that = doc(ten_khoi, f"{ten}_tokensOwed{k}", lan)
            ok &= that == vt["no"][k]
        print(f"{ten:>6}: phi0 = {vt['no'][0]:>20} ({tp(vt['no'][0])})  phi1 = {vt['no'][1]:>20} ({tp(vt['no'][1])})")
    print("khop_pool_tokensOwed:", ok)
    return ok


# ---------------------------------------------------------------- 1
print("PHI_SAU_MOT_LENH  (lenh doi 100 token0 cua chuong 4)")
p = dung()
nk = []
a0, a1 = p.swap(True, 100 * E18, nhat_ky=nk)
in_buoc(nk)
print("fg0", p.fg0, " khop_pool:", p.fg0 == doc("PHI_SAU_MOT_LENH", "sau1_fg0"))
for t in (13200, 13800):
    print(f"fo0({t}) =", p.fo[t][0], " khop_pool:", p.fo[t][0] == doc("PHI_SAU_MOT_LENH", f"fo0_{t}"))
print("fo0(13800)/2^128*1e18 =", f"{p.fo[13800][0] * E18 / Q128:.6f}", "  fo0(13200)/2^128*1e18 =", f"{p.fo[13200][0] * E18 / Q128:.6f}",
      "  fg0/2^128*1e18 =", f"{p.fg0 * E18 / Q128:.6f}")
for ten, a, b, _ in VT:
    fi = p.phi_trong(a, b)[0]
    print(f"phi_trong0 {ten:>6} [{a}, {b}] = {fi}  (x1e18/2^128 = {fi * E18 / Q128:.6f})")
# phần của từng vị thế tính bằng phân số, chưa làm tròn
f1, f2, f3 = (b["phi"] for b in nk)
ly = {"alice": Fraction(f1, 6) + Fraction(2 * f2, 5) + f3, "bob": Fraction(5 * f1, 6), "carol": Fraction(3 * f2, 5)}
for ten in ly:
    print(f"ly_thuyet {ten:>6} = {float(ly[ten]) / E18:.9f}")
so_vi_the(p, "PHI_SAU_MOT_LENH")
tong_phi = f1 + f2 + f3
tong_no = sum(p.vi_the[(t, a, b)]["no"][0] for t, a, b, _ in VT)
print("tong_phi", tong_phi, " tong_ghi_cho_vi_the", tong_no, " con_du_trong_pool", tong_phi - tong_no)

# ---------------------------------------------------------------- 2
print("\nHAI_LENH  (doi nguoc 400 token1)")
nk = []
b0, b1 = p.swap(False, 400 * E18, nhat_ky=nk)
in_buoc(nk)
print("amount0", b0, "amount1", b1, " khop_pool:", b0 == doc("HAI_LENH", "amount0") and b1 == doc("HAI_LENH", "amount1"))
print("tick", p.tick, "L", p.L // E18, " khop_pool:", p.tick == doc("HAI_LENH", "sau2_tick") and p.s == doc("HAI_LENH", "sau2_sqrtPriceX96"))
print("gia_cuoi", f"{(p.s / Q96) ** 2:.6f}")
print("fg1", p.fg1, " khop_pool:", p.fg1 == doc("HAI_LENH", "sau2_fg1"))
for t in (13200, 13800):
    ok = p.fo[t][0] == doc("HAI_LENH", f"fo0_{t}") and p.fo[t][1] == doc("HAI_LENH", f"fo1_{t}")
    print(f"fo({t}) x1e18/2^128 = ({p.fo[t][0] * E18 / Q128:.6f}, {p.fo[t][1] * E18 / Q128:.6f})  khop_pool:", ok)
so_vi_the(p, "HAI_LENH", lan=0)
p_hai = p

# ---------------------------------------------------------------- 3
print("\nVI_THE_MO_SAU  (Erin mo [13500, 13800] L = 1000 khi tick = 13873)")
# dựng lại từ đầu: ở phép thử này không ai gọi burn(0) giữa các lệnh, nên phí của ba vị thế cũ
# được tính một lần cho cả ba lệnh (ít hơn một lần làm tròn xuống so với tính sau từng lệnh)
p = dung()
p.swap(True, 100 * E18)
p.swap(False, 400 * E18)
p.sua("erin", 13500, 13800, 1000 * E18)
fi = p.vi_the[("erin", 13500, 13800)]["fi"]
print("phi_trong0_luc_mo", fi[0])
print("  = 2^256 -", (1 << 256) - fi[0], " khop_pool:", fi[0] == doc("VI_THE_MO_SAU", "erin_feeGrowthInside0Last", 0))
print("  phan_bu x1e18/2^128 =", f"{((1 << 256) - fi[0]) * E18 / Q128:.6f}", "  (= fo0(13500) - fo0(13800))")
print("phi_trong1_luc_mo = 2^256 -", (1 << 256) - fi[1], " khop_pool:", fi[1] == doc("VI_THE_MO_SAU", "erin_feeGrowthInside1Last", 0))
nk = []
c0, c1 = p.swap(True, 50 * E18, nhat_ky=nk)
in_buoc(nk)
print("amount1", c1, "tick", p.tick, "L", p.L // E18, " khop_pool:", c1 == doc("VI_THE_MO_SAU", "amount1") and p.tick == doc("VI_THE_MO_SAU", "sau3_tick"))
vt = p.sua("erin", 13500, 13800, 0)
print("phi_trong0_sau_lenh", vt["fi"][0], " (khong con tran)")
print("erin_phi0", vt["no"][0], f"({tp(vt['no'][0])})", " khop_pool:", vt["no"][0] == doc("VI_THE_MO_SAU", "erin_tokensOwed0"))
print("ly_thuyet_erin = phi_buoc_2 / 6 =", f"{nk[1]['phi'] / 6 / E18:.9f}")
so_vi_the(p, "VI_THE_MO_SAU")
print("neu_tinh_phi_sau_tung_lenh: alice", p_hai.vi_the[("alice", 0, 27720)]["no"][0], "+ phan cua lenh 3 ->", end=" ")
p_hai.sua("erin", 13500, 13800, 1000 * E18)
p_hai.swap(True, 50 * E18)
print(p_hai.sua("alice", 0, 27720, 0)["no"][0], " (it hon 1 don vi nho nhat)")

# ---------------------------------------------------------------- 4
print("\nRUT_VA_THU  (Bob rut toan bo sau lenh doi 100 token0)")
p = dung()
s0 = 2 * Q96
sa, sb = v.get_sqrt_ratio_at_tick(13800), v.get_sqrt_ratio_at_tick(13920)
nap0 = v.get_amount0_delta(s0, sb, 10000 * E18, True)
nap1 = v.get_amount1_delta(sa, s0, 10000 * E18, True)
p.swap(True, 100 * E18)
rut0 = v.get_amount0_delta(sa, sb, 10000 * E18, False)
vt = p.sua("bob", 13800, 13920, -10000 * E18)
print("bob_nap", tp(nap0), "A +", tp(nap1), "B")
print("bob_rut", rut0, f"({tp(rut0)} A) + 0 B", " khop_pool:", rut0 == doc("RUT_VA_THU", "burn_amount0"))
print("bob_phi0", vt["no"][0], " tong_thu", rut0 + vt["no"][0], " khop_pool:", rut0 + vt["no"][0] == doc("RUT_VA_THU", "bob_thu0"))
gia_cuoi = (p.s / Q96) ** 2
for nhan, gia in (("gia_ban_dau_4", 4.0), ("gia_sau_lenh", gia_cuoi)):
    giu = nap0 / E18 * gia + nap1 / E18
    co = (rut0 + vt["no"][0]) / E18 * gia
    print(f"gia_tri_theo_{nhan} ({gia:.4f}): neu_giu_token = {giu:.4f} B   sau_khi_rut = {co:.4f} B   chenh = {co - giu:+.4f} B")
print("gia_trung_binh_Bob_mua_A =", f"{nap1 / (rut0 - nap0):.6f}", " (B cho moi A, chua ke phi)")
print("tick_con_lai", sorted(p.gross), " bitmap_tu_0", f"0x{p.bitmap.tu[0]:064x}",
      " khop_pool:", f"0x{p.bitmap.tu[0]:064x}" == re.search(r"bitmap_tu_0_sau (0x[0-9a-f]+)", khoi("RUT_VA_THU")).group(1))

# ---------------------------------------------------------------- 5
print("\nPHI_GIAO_THUC  (mau so 6 cho ca hai token)")
p = dung()
p.mau_gt0 = p.mau_gt1 = 6
nk = []
p.swap(True, 100 * E18, nhat_ky=nk)
print("slot0.feeProtocol = 6 + 6 * 16 =", 6 + 6 * 16)
print("phi_tung_buoc_sau_khi_tru_phan_giao_thuc", [b["phi"] for b in nk])
print("phi_giao_thuc", p.phi_gt0, f"({tp(p.phi_gt0, 9)})", " khop_pool:", p.phi_gt0 == doc("PHI_GIAO_THUC", "protocolFees0"))
print("fg0", p.fg0, " khop_pool:", p.fg0 == doc("PHI_GIAO_THUC", "gt_fg0"))
so_vi_the(p, "PHI_GIAO_THUC")
print("ti_le_giao_thuc_tren_tong_phi =", f"{p.phi_gt0 / (p.phi_gt0 + sum(b['phi'] for b in nk)):.6f}")

# ---------------------------------------------------------------- 6
print("\nORACLE")
ticks = [13863, 13118, doc("ORACLE", "tick_hien_tai")]
tc = [0]
for t in ticks:
    tc.append(tc[-1] + t * 600)
print("tickCumulative_tai_0_600_1200_1800", tc)
that = {k: int(re.search(rf"observe {k} tickCum (-?\d+)", khoi("ORACLE")).group(1)) for k in (0, 300, 900, 1800)}
ly_ = {0: tc[3], 300: tc[2] + ticks[2] * 300, 900: tc[1] + (tc[2] - tc[1]) // 600 * 300, 1800: 0}
print("observe", that, " khop_tinh_tay:", that == ly_)
tb = (that[0] - that[1800]) // 1800
print("tick_trung_binh_30_phut", tb, " gia_trung_binh_nhan =", f"{1.0001 ** tb:.6f}")
gia = [1.0001 ** t for t in ticks]
print("gia_tung_doan", [f"{g:.6f}" for g in gia], " trung_binh_cong =", f"{sum(gia) / 3:.6f}", " trung_binh_nhan_chinh_xac =", f"{1.0001 ** (sum(ticks) / 3):.6f}")
print("tick_trung_binh_10_phut_cuoi", (that[0] - (tc[2])) // 600, " 15_phut_cuoi", (that[0] - that[900]) // 900)
spl = [0, 600 * Q128 // (12000 * E18)]
spl.append(spl[1] + 600 * Q128 // (2000 * E18))
spl.append(spl[2] + 600 * Q128 // (12000 * E18))
that_spl = int(re.search(r"observe 0 tickCum -?\d+ spl (\d+)", khoi("ORACLE")).group(1))
print("secondsPerLiquidity_tai_1800", spl[3], " khop_pool:", spl[3] == that_spl)
print("thanh_khoan_trung_binh_dieu_hoa_30_phut =", f"{1800 * Q128 / spl[3] / E18:.2f}", " (trung binh cong: ", f"{(12000 + 2000 + 12000) / 3:.2f})")

# ---------------------------------------------------------------- 7
print("\nTHAO_TUNG_GIA")
d = lambda ten: doc("THAO_TUNG_GIA", ten)
ta, tve = d("a_tick_sau_khi_day"), d("a_tick_sau_khi_keo_lai")
print("a: tick 13863 ->", ta, "->", tve, " gia_giao_ngay_khi_bi_day =", f"{1.0001 ** ta:.4f}", f"({(1.0001 ** (ta - 13863) - 1) * 100:+.2f}%)")
print("a: tick_tb_30_phut =", d("a_tick_tb_30_phut"), " (khong doi)")
print("a: A_mat =", tp(d("a_A_bo_ra") - d("a_A_thu_ve")), " = ", f"{(d('a_A_bo_ra') - d('a_A_thu_ve')) / d('a_A_bo_ra') * 100:.3f}% luong da dung")
tb_ = d("b_tick_sau_khi_day")
ly_b = (tve * 1788 + tb_ * 12) // 1800
print("b: tick", tve, "->", tb_, " giu 12 giay; tick_tb_30_phut =", d("b_tick_tb_30_phut_dau_khoi_sau"), " tinh_tay =", ly_b)
print("b: lech_tb_30_phut =", d("b_tick_tb_30_phut_dau_khoi_sau") - tve, "tick =", f"{(1.0001 ** (d('b_tick_tb_30_phut_dau_khoi_sau') - tve) - 1) * 100:+.3f}%",
      "  lech_tb_5_phut =", d("b_tick_tb_5_phut") - tve, "tick =", f"{(1.0001 ** (d('b_tick_tb_5_phut') - tve) - 1) * 100:+.3f}%",
      "  tinh_tay_5_phut =", (tve * 288 + tb_ * 12) // 300)
print("b: A_mat =", tp(d("b_A_bo_ra") - d("b_A_thu_ve")))

# ---------------------------------------------------------------- 8
print("\nFLASH  (vay 100 token0)")
phi = v.mul_div_up(100 * E18, 3000, 10 ** 6)
tang = v.mul_div(phi, Q128, 12000 * E18)
print("phi", phi, " fg0_tang", tang, " khop_pool:", tang == doc("FLASH", "sau_fg0"))
print("alice", v.mul_div(tang, 2000 * E18, Q128), "bob", v.mul_div(tang, 10000 * E18, Q128), "carol 0",
      " khop_pool:", v.mul_div(tang, 2000 * E18, Q128) == doc("FLASH", "alice_tokensOwed0") and v.mul_div(tang, 10000 * E18, Q128) == doc("FLASH", "bob_tokensOwed0"))

# ---------------------------------------------------------------- 9
print("\nNFT  (khoang [13800, 13920], gia can 2)")


def thanh_khoan(s, sa, sb, x, y):  # LiquidityAmounts.getLiquidityForAmounts, trường hợp giá trong khoảng
    l0 = v.mul_div(x, v.mul_div(s, sb, Q96), sb - s)
    l1 = v.mul_div(y, Q96, s - sa)
    return l0, l1


for ten, x, y in (("erin", 10, 100), ("frank", 30, 100)):
    l0, l1 = thanh_khoan(s0, sa, sb, x * E18, y * E18)
    L = min(l0, l1)
    dung0, dung1 = v.get_amount0_delta(s0, sb, L, True), v.get_amount1_delta(sa, s0, L, True)
    ok = L == doc("NFT", f"{ten}_L") and dung0 == doc("NFT", f"{ten}_dung_A") and dung1 == doc("NFT", f"{ten}_dung_B")
    print(f"{ten}: muon {x} A + {y} B   L_theo_A = {l0 / E18:.4f}  L_theo_B = {l1 / E18:.4f}  ->  L = {L / E18:.4f}")
    print(f"   dung {tp(dung0)} A + {tp(dung1)} B   khop_pool:", ok)
L1, L2 = doc("NFT", "erin_L"), doc("NFT", "frank_L")
Ltong = 12000 * E18 + L1 + L2
phi = (10 * E18) - v.mul_div(10 * E18, 10 ** 6 - 3000, 10 ** 6)  # ước lượng; số đúng lấy từ fg
fg = doc("NFT", "sau_doi_fg0")
print("thanh_khoan_pool", Ltong, " khop_pool:", Ltong == doc("NFT", "pool_liquidity"))
print("erin_phi0", v.mul_div(fg, L1, Q128), " khop_pool:", v.mul_div(fg, L1, Q128) == doc("NFT", "erin_thu0"))
print("vi_the_chung_cua_NPM_duoc_ghi", v.mul_div(fg, L1 + L2, Q128), " con_lai_sau_khi_erin_thu", v.mul_div(fg, L1 + L2, Q128) - v.mul_div(fg, L1, Q128),
      " khop_pool:", v.mul_div(fg, L1 + L2, Q128) - v.mul_div(fg, L1, Q128) == doc("NFT", "sau_khi_erin_thu_tokensOwed0"))
print("phan_cua_frank_chua_ghi_trong_NPM", v.mul_div(fg, L2, Q128))
