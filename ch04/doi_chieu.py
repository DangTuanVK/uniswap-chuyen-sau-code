"""Chạy lại lệnh đổi của chương 4 bằng bản Python của vòng lặp swap và so với kết quả của pool thật.

Đọc ch04/ket-qua/swap-v3.txt (do `forge test` in ra). Chạy từ thư mục code/:

    python ch04/doi_chieu.py > ch04/ket-qua/doi-chieu.txt
"""
import re, sys
sys.path.insert(0, "thuvien")
import v3toan as v
from v3toan import Q96, Q128

E18 = 10 ** 18
NHAT_KY = open("ch04/ket-qua/swap-v3.txt", encoding="utf8").read()
def doc(khoi, ten):
    doan = NHAT_KY.split(khoi, 1)[1].split("[PASS]", 1)[0]
    return int(re.search(ten + r" (-?\d+)", doan).group(1))

def dung():
    p = v.Pool(3000, 60, 2 * Q96)
    p.nap(0, 27720, 2000 * E18)
    p.nap(13800, 13920, 10000 * E18)
    p.nap(13200, 13800, 3000 * E18)
    return p

p = dung()
print("TRANG_THAI")
print("tick_hien_tai", p.tick, " thanh_khoan", p.L // E18)
print("liquidityNet", {t: n // E18 for t, n in sorted(p.net.items())})
for w in sorted(p.bitmap.tu):
    print("bitmap_tu", w, "cac_bit", [i for i in range(256) if p.bitmap.tu[w] >> i & 1], " hex", f"0x{p.bitmap.tu[w]:064x}")
print("tick_chia_60", {t: t // 60 for t in sorted(p.net)})
# dự trữ thật của ba vị thế (làm tròn lên, như khi nạp)
tong0 = tong1 = 0
for ten, (a, b, L) in (("alice", (0, 27720, 2000)), ("bob", (13800, 13920, 10000)), ("carol", (13200, 13800, 3000))):
    sa, sb = v.get_sqrt_ratio_at_tick(a), v.get_sqrt_ratio_at_tick(b)
    s = 2 * Q96
    a0 = v.get_amount0_delta(s, sb, L * E18, True) if s < sb else 0
    a1 = v.get_amount1_delta(sa, min(s, sb), L * E18, True) if s > sa else 0
    if s <= sa:
        a0 = v.get_amount0_delta(sa, sb, L * E18, True)
    tong0 += a0; tong1 += a1
    print(f"vi_the_{ten}: token0 = {a0 / E18:.6f}  token1 = {a1 / E18:.6f}")
print("tong_token0", tong0, " tong_token1", tong1)
print("khop_so_du_pool", tong0 == doc("TRANG_THAI", "so_du_pool_A"), tong1 == doc("TRANG_THAI", "so_du_pool_B"))

print()
print("DOI_100  (zeroForOne, luong vao co dinh 100 token0, phi 0,3%)")
nk = []
a0, a1 = p.swap(True, 100 * E18, nhat_ky=nk)
print("buoc  tick_ke  L       can_gia_dau      can_gia_cuoi     vao            phi          ra              cham_tick")
for i, b in enumerate(nk, 1):
    print(f"{i:4d}  {b['tick_ke']:7d}  {b['L'] // E18:5d}  {b['sqrt_dau'] / Q96:.12f}  {b['sqrt_cuoi'] / Q96:.12f}  {b['vao'] / E18:12.6f}  {b['phi'] / E18:10.6f}  {b['ra'] / E18:12.6f}  {b['cham']}")
print("amount0", a0, " amount1", a1)
print("sqrtPriceX96_cuoi", p.s, " tick_cuoi", p.tick, " L_cuoi", p.L // E18)
print("gia_dau", 4.0, " gia_cuoi", f"{(p.s / Q96) ** 2:.9f}", " ti_le_doi_trung_binh", f"{-a1 / a0:.9f}")
print("tong_phi", sum(b["phi"] for b in nk), " = ", f"{sum(b['phi'] for b in nk) / E18:.18f}")
print("feeGrowthGlobal0X128", p.fg0)
print("khop_pool:",
      "ra", -a1 == doc("DOI_100", "token_B_nhan"),
      "sqrt", p.s == doc("DOI_100", "sau sqrtPriceX96"),
      "tick", p.tick == doc("DOI_100", "tick"),
      "feeGrowth", p.fg0 == doc("DOI_100", "feeGrowthGlobal0X128"))
print("phi_moi_don_vi_thanh_khoan_tung_buoc_x1e18:", [f"{b['phi'] / b['L'] * E18:.3f}" for b in nk])

print()
print("GIOI_HAN_GIA  (dung tai tick 13800)")
p = dung()
a0, a1 = p.swap(True, 100 * E18, gioi_han=v.get_sqrt_ratio_at_tick(13800))
print("amount0", a0, " amount1", a1, " tick", p.tick, " L", p.L // E18)
print("khop_pool:", a0 == doc("GIOI_HAN_GIA", "token_A_da_dung"), -a1 == doc("GIOI_HAN_GIA", "token_B_nhan"), p.tick == doc("GIOI_HAN_GIA", "tick"))

print()
print("LUONG_RA_CO_DINH  (rut dung 50 token1)")
p = dung()
a0, a1 = p.swap(True, -50 * E18)
print("amount0", a0, " amount1", a1, " tick", p.tick)
print("khop_pool:", a0 == doc("LUONG_RA_CO_DINH", "token_A_tra"), p.tick == doc("LUONG_RA_CO_DINH", "tick"))

print()
print("SO_SANH  (cung lenh doi 100 token0, phi 0,3%)")
for ten, vt in (("chi_vi_the_rong_L_2000", [(0, 27720, 2000)]), ("ba_vi_the", [(0, 27720, 2000), (13800, 13920, 10000), (13200, 13800, 3000)]), ("mot_vi_the_L_12000_tren_[0,27720]", [(0, 27720, 12000)])):
    q = v.Pool(3000, 60, 2 * Q96)
    for a, b, L in vt:
        q.nap(a, b, L * E18)
    x0, x1 = q.swap(True, 100 * E18)
    print(f"{ten:36s} ra = {-x1 / E18:12.6f}  gia_cuoi = {(q.s / Q96) ** 2:.6f}")
print("v2_du_tru_1000_4000:", f"{100 * 997 * 4000 / (1000 * 1000 + 100 * 997):.6f}")

print()
print("BITMAP  (ban Python cua nextInitializedTickWithinOneWord, khoang cach tick 1)")
bm = v.Bitmap(1)
for t in (0, 220, 230, 232, 462):
    bm.lat(t)
for t, lte in ((231, True), (229, True), (219, True), (-1, True), (232, False), (255, False)):
    print("tim", t, "xuong" if lte else "len", "->", bm.ke_tiep(t, lte))
print("vi_tri(tick 13800 / 60 = 230):", v.Bitmap.vi_tri(230), " vi_tri(462):", v.Bitmap.vi_tri(462), " vi_tri(-1):", v.Bitmap.vi_tri(-1))

print()
print("BAI_TOAN")
# Bài 1: bước 1 tính tay
s, st = 2 * Q96, v.get_sqrt_ratio_at_tick(13800)
print("bai1: can_gia_tick_13800 =", f"{st / Q96:.12f}", " 1/can =", f"{Q96 / st:.12f}", " vao_toi_da =", f"{12000 * (Q96 / st - 0.5):.6f}", " ra =", f"{12000 * (2 - st / Q96):.6f}")
print("bai1: phi = vao * 3000/997000 =", f"{v.get_amount0_delta(st, s, 12000 * E18, True) * 3000 / 997000 / E18:.6f}")
# Bài 3: lượng vào cần để đưa giá tới tick 13200, và tới tick 0
p = dung(); nk = []
p.swap(True, 10**30, gioi_han=v.get_sqrt_ratio_at_tick(13200), nhat_ky=nk)
print("bai3: vao_toi_tick_13200 =", f"{sum(b['vao'] + b['phi'] for b in nk) / E18:.6f}", " ra =", f"{sum(b['ra'] for b in nk) / E18:.6f}")
p = dung(); nk = []
p.swap(True, 10**30, gioi_han=v.get_sqrt_ratio_at_tick(0), nhat_ky=nk)
print("bai3: vao_toi_tick_0 =", f"{sum(b['vao'] + b['phi'] for b in nk) / E18:.6f}", " ra =", f"{sum(b['ra'] for b in nk) / E18:.6f}", " so_buoc", len(nk), " L_cuoi", p.L)
# Bài 4: vượt mọi thanh khoản
p = dung(); nk = []
a0, a1 = p.swap(True, 5000 * E18, nhat_ky=nk)
print("bai4: doi_5000: amount0 =", f"{a0 / E18:.6f}", " amount1 =", f"{a1 / E18:.6f}", " so_buoc", len(nk), " tick_cuoi", p.tick, " sqrt_cuoi == MIN+1:", p.s == v.MIN_SQRT_RATIO + 1)
print("bai4: cac_buoc_sau_khi_het_thanh_khoan:", [(b["tick_ke"], b["init"], b["L"]) for b in nk[3:8]], "...")
