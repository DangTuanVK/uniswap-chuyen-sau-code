"""Các bảng số của chương 2, tính bằng số nguyên và phân số chính xác.

Chạy từ thư mục code/:  python ch02/duong_cong.py
"""
from fractions import Fraction as F
from math import isqrt

X, Y = 1000, 4000  # dự trữ của ví dụ xuyên suốt (token A, token B)

def ra(vao, x, y, phi=True):
    """Lượng ra theo UniswapV2Library.getAmountOut (phi=True) hoặc không phí."""
    if phi:
        return F(vao * 997 * y, x * 1000 + vao * 997)
    return F(vao * y, x + vao)

print("TRUOT_GIA  (du tru 1000 A, 4000 B; gia bien 4 B/A)")
print("vao_A  ra_B_khong_phi  ra_B_co_phi  gia_thuc_hien  truot_gia_%")
for vao in (1, 10, 50, 100, 250, 500, 1000):
    r0, r1 = ra(vao, X, Y, False), ra(vao, X, Y)
    gia = r1 / vao
    print(f"{vao:5d}  {float(r0):14.4f}  {float(r1):11.4f}  {float(gia):13.4f}  {float((4 - gia) / 4 * 100):10.2f}")

print()
print("SO_NGUYEN  (getAmountOut tren don vi nho nhat)")
for vao, x, y in ((100, 1000, 4000), (1, 1000, 4000), (3, 1000, 4000), (1, 4000, 1000)):
    print(f"vao={vao} x={x} y={y} ra={vao * 997 * y // (x * 1000 + vao * 997)} chinh_xac={float(ra(vao, x, y)):.4f}")

print()
print("TON_THAT_TAM_THOI  (gia tri vi the so voi giu nguyen, khong tinh phi)")
print("ti_le_gia  gia_tri_pool/giu_nguyen  ton_that_%")
for r in (F(1, 4), F(1, 2), F(4, 5), F(1), F(5, 4), F(2), F(4), F(10)):
    # 2*sqrt(r)/(1+r): dùng số thực cho căn, đủ 6 chữ số
    v = 2 * float(r) ** 0.5 / (1 + float(r))
    print(f"{float(r):9.2f}  {v:23.6f}  {(1 - v) * 100:10.3f}")

print()
print("PHI_GIAO_THUC  (cong thuc cua _mintFee)")
E18 = 10**18
k1 = (1000 * E18) * (4000 * E18)
vao = 100 * E18
raB = vao * 997 * 4000 * E18 // (1000 * E18 * 1000 + vao * 997)
k2 = (1100 * E18) * (4000 * E18 - raB)
c1, c2, s = isqrt(k1), isqrt(k2), 2000 * E18
print("can_k_truoc", c1)
print("can_k_sau", c2)
print("lp_duc_cho_kho", s * (c2 - c1) // (c2 * 5 + c1))
print("phan_cua_kho", float(F(s * (c2 - c1) // (c2 * 5 + c1), s)))
print("mot_phan_sau_muc_tang_can_k", float(F(c2 - c1, c2) / 6))

print()
print("FLASH_SWAP  (vay 500 B, tra bang B)")
vay = 500 * E18
print("tra_toi_thieu", -(-vay * 1000 // 997))
print("phi_hieu_dung_%", float(F(-(-vay * 1000 // 997) - vay, vay) * 100))

print()
print("VI_DU_WHITEPAPER  (phuong trinh 8: 100 DAI + 1 ETH, sau do 96 DAI + 1,5 ETH, s1 = 10)")
ti_so = F(12 - 10, 5 * 12 + 10)   # can(1,5*96) = 12, can(1*100) = 10
print("ti_so_(can_k2-can_k1)/(5*can_k2+can_k1)", float(ti_so))
print("sm_theo_cong_thuc_7", float(ti_so * 10))
print("phan_cua_kho_trong_pool", float(ti_so * 10 / (10 + ti_so * 10)))
print("mot_phan_sau_cua_f", float(F(1, 6) * (1 - F(10, 12))))
print("phi_flash_tuong_doi_3/997_%", float(F(3, 997) * 100))
