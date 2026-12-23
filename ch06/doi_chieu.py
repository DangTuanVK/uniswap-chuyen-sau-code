"""Tính lại các con số của chương 6 và so với kết quả của PoolManager thật.

Đọc ch06/ket-qua/ke-toan-v4.txt (do `forge test` in ra). Chạy từ thư mục code/:

    python ch06/doi_chieu.py > ch06/ket-qua/doi-chieu.txt

Phần số học của một lệnh đổi trong v4 giống v3 (chương 7 đọc mã), nên bản Python của pool v3 ở
thuvien/v3toan.py được dùng lại để tính lượng ra.
"""
import re, sys
sys.path.insert(0, "thuvien")
import v3toan as v
from v3toan import Q96

E18 = 10 ** 18
NHAT_KY = open("ch06/ket-qua/ke-toan-v4.txt", encoding="utf8").read()


def khoi(ten):
    return NHAT_KY.split("\n  " + ten + "\n", 1)[1].split("[PASS]", 1)[0]


def doc(ten_khoi, ten, lan=-1):
    return int(re.findall(r"\b" + ten + r" (-?\d+)", khoi(ten_khoi))[lan])


def pool(L):
    p = v.Pool(3000, 60, Q96)
    p.nap(-887220, 887220, L * E18)
    return p


def tp(x, n=6):
    return f"{x / E18:.{n}f}"


print("HAI_CHANG  (10 A -> B -> C, hai pool gia 1, thanh khoan 1000, phi 0,3%)")
p1, p2 = pool(1000), pool(1000)
a0, a1 = p1.swap(True, 10 * E18)
b0, b1 = p2.swap(True, -a1)
print("chang_1: vao", a0, "ra", -a1, f"({tp(-a1)})", " khop_v4:", -a1 == doc("HAI_CHANG", "chang_1_delta1"))
print("chang_2: vao", b0, "ra", -b1, f"({tp(-b1)})", " khop_v4:", -b1 == doc("HAI_CHANG", "chang_2_delta1"))
print("v4_bang_v3:", doc("HAI_CHANG", "v4_C_nhan") == doc("HAI_CHANG", "v3_C_nhan"))
# công thức tích không đổi của chương 2 với dự trữ ảo x = y = L (giá 1), bỏ qua giới hạn của khoảng
x = y = 1000.0
r1 = y * 10 * 0.997 / (x + 10 * 0.997)
r2 = y * r1 * 0.997 / (x + r1 * 0.997)
print("cong_thuc_v2: chang_1", f"{r1:.6f}", " chang_2", f"{r2:.6f}")
print("so_no_sau_chang_1: A", -a0, " B", -a1, " -> 2 khoan khac 0")
print("so_no_sau_chang_2: A", -a0, " B", -a1 - b0, " C", -b1, " -> 2 khoan khac 0")
print("so_lan_chuyen_ERC20: v4", doc("HAI_CHANG", "v4_so_lan_chuyen_ERC20"), " v3", doc("HAI_CHANG", "v3_so_lan_chuyen_ERC20"))

print("\nGAS  (moi phep do mot phep thu rieng, cung trang thai dau; so cua chuoi thu, khong phai mainnet)")
g = {k: doc(n, k) for n, k in (("GAS_HAI_CHANG_V4", "v4_gas_hai_chang"), ("GAS_HAI_CHANG_V3", "v3_gas_hai_chang"),
                               ("GAS_MOT_CHANG_V4", "v4_gas_mot_chang"), ("GAS_MOT_CHANG_V3", "v3_gas_mot_chang"))}
for k, x_ in g.items():
    print(f"{k:>18} {x_}")
print("hai_chang: v4/v3 =", f"{g['v4_gas_hai_chang'] / g['v3_gas_hai_chang']:.3f}", "  mot_chang: v4/v3 =", f"{g['v4_gas_mot_chang'] / g['v3_gas_mot_chang']:.3f}")
print("chang_thu_hai_them: v4", g["v4_gas_hai_chang"] - g["v4_gas_mot_chang"], " v3", g["v3_gas_hai_chang"] - g["v3_gas_mot_chang"])
t3, t4 = doc("TAO_POOL", "v3_gas_tao_va_khoi_tao"), doc("TAO_POOL", "v4_gas_khoi_tao")
print("tao_pool: v3", t3, " v4", t4, " v4/v3 =", f"{t4 / t3 * 100:.2f}%", " giam", f"{(1 - t4 / t3) * 100:.2f}%")
print("claims: lan_1", doc("CLAIMS_6909", "lan_1_gas"), " lan_2", doc("CLAIMS_6909", "lan_2_gas"))

print("\nETH  (pool ETH/A gia 1, thanh khoan 100)")
pe = pool(100)
e0, e1 = pe.swap(True, 1 * E18)
f0, f1 = pe.swap(False, 1 * E18)
print("1 ETH -> A:", -e1, " khop_v4:", -e1 == doc("ETH", "doi_1_ETH_nhan_A"))
print("1 A -> ETH:", -f0, " khop_v4:", -f0 == doc("ETH", "doi_1_A_nhan_ETH"))

print("\nCLAIMS_6909")
pc = pool(1000)
c0, c1 = pc.swap(True, 10 * E18)
d0, d1 = pc.swap(False, -c1)
print("lan_1: nhan", -c1, "B duoi dang so du 6909", " khop_v4:", -c1 == doc("CLAIMS_6909", "so_du_6909_B"))
print("lan_2: doi lai", -c1, "B, nhan", -d0, "A", " khop_v4:", -d0 == doc("CLAIMS_6909", "so_du_6909_A_sau"))
print("mat_sau_hai_lan_doi (phi cua hai lenh):", tp(10 * E18 + d0), "A")

print("\nNAP  (luong token cua mot vi the L tren [-887220, 887220] tai gia 1)")
sa, sb = v.get_sqrt_ratio_at_tick(-887220), v.get_sqrt_ratio_at_tick(887220)
for L in (1000, 100):
    n0 = v.get_amount0_delta(Q96, sb, L * E18, True)
    n1 = v.get_amount1_delta(sa, Q96, L * E18, True)
    print(f"L = {L}: token0 {n0}  token1 {n1}")
tongA = v.get_amount0_delta(Q96, sb, 1000 * E18, True) + v.get_amount1_delta(sa, Q96, 100 * E18, True)
print("A_trong_PoolManager_sau_setUp", tongA, " khop_v4:", tongA == doc("DOC_TRANG_THAI", "so_du_A_cua_PoolManager"))
