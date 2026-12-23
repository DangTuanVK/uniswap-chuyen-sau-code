"""Tính lại các con số của chương 8 và so với kết quả của các hook trên PoolManager thật.

Đọc ch08/ket-qua/hooks.txt (do `forge test` in ra). Chạy từ thư mục code/ (cần `cast` của Foundry
để tính Keccak-256):

    python ch08/doi_chieu.py > ch08/ket-qua/doi-chieu.txt
"""
import re, subprocess, sys
sys.path.insert(0, "thuvien")
import v3toan as v
from v3toan import Q96, Q128

E18 = 10 ** 18
NHAT_KY = open("ch08/ket-qua/hooks.txt", encoding="utf8").read()
CO = {"beforeInitialize": 13, "afterInitialize": 12, "beforeAddLiquidity": 11, "afterAddLiquidity": 10,
      "beforeRemoveLiquidity": 9, "afterRemoveLiquidity": 8, "beforeSwap": 7, "afterSwap": 6,
      "beforeDonate": 5, "afterDonate": 4, "beforeSwapReturnsDelta": 3, "afterSwapReturnsDelta": 2,
      "afterAddLiquidityReturnsDelta": 1, "afterRemoveLiquidityReturnsDelta": 0}


def khoi(ten):
    return NHAT_KY.split("\n  " + ten + "\n", 1)[1].split("[PASS]", 1)[0]


def doc(ten_khoi, ten, lan=-1):
    return int(re.findall(r"\b" + ten + r" (-?\d+)", khoi(ten_khoi))[lan])


def chuoi(ten_khoi, ten):
    return re.search(r"\b" + ten + r" (\S+)", khoi(ten_khoi)).group(1)


def keccak(hex_):
    return subprocess.run(["cast", "keccak", hex_], capture_output=True, text=True, check=True).stdout.strip()


def pool(phi):
    p = v.PoolViThe(phi, 60, Q96)
    p.sua("nen", -887220, 887220, 1000 * E18)
    return p


def tp(x, n=6):
    return f"{x / E18:.{n}f}"


print("DIA_CHI  (dia chi CREATE2 = 20 byte cuoi cua keccak256(0xff ++ nguoi trien khai ++ salt ++ keccak256(ma khoi tao)))")
nguoi = chuoi("DIA_CHI", "nguoi_trien_khai")
for ten, co in (("ghi", [k for k in CO if CO[k] >= 4]), ("phi", ["afterInitialize", "beforeSwap"]),
                ("hoa_hong", ["afterSwap", "afterSwapReturnsDelta"]), ("lenh", ["afterSwap"])):
    dc, salt, bam = chuoi("DIA_CHI", ten + "_dia_chi"), doc("DIA_CHI", ten + "_salt"), chuoi("DIA_CHI", ten + "_bam_ma_khoi_tao")
    tinh = "0x" + keccak("0xff" + nguoi[2:] + f"{salt:064x}" + bam[2:])[-40:]
    bit = int(dc, 16) & 0x3FFF
    mong = sum(1 << CO[k] for k in co)
    print(f"{ten:>8}: salt {salt:>6}  dia_chi {dc}  14_bit_thap {bit:014b}  khop_cong_thuc:", tinh.lower() == dc.lower(),
          " khop_co:", bit == mong, f" so_lan_thu {salt + 1}")
print("so_lan_thu_ky_vong_cho_14_bit:", 2 ** 14)

print("\nPHI_THEO_CO  (pool gia 1, L = 1000; phi tra ve tu beforeSwap theo co lenh)")
for luong, phi in ((1, 500), (50, 3000), (200, 10000)):
    p = pool(phi)
    _, ra = p.swap(True, luong * E18)
    that = int(re.search(rf"doi_{luong}_A_nhan_B (\d+) phi_trong_su_kien (\d+)", khoi("PHI_THEO_CO")).group(1))
    print(f"doi {luong:>3} A, phi {phi:>5}: nhan {-ra} ({tp(-ra)})  khop_v4:", -ra == that)

print("\nHOA_HONG  (0,1% tren loai tien khong duoc neu luong)")
p = pool(3000)
_, ra = p.swap(True, 10 * E18)
hh = -ra * 1000 // 10 ** 6
m = re.search(r"co_hook_vao_co_dinh: (-?\d+) (-?\d+)", khoi("HOA_HONG"))
print("vao_co_dinh 10 A: pool tra", -ra, " hoa_hong", hh, " nguoi doi nhan", -ra - hh, " khop_v4:", -ra - hh == int(m.group(2)) and hh == doc("HOA_HONG", "hook_giu_B"))
p2 = pool(3000)
p2.swap(True, 10 * E18)  # trạng thái của pool có hook sau lệnh đầu
vao, _ = p2.swap(True, -5 * E18)
hh2 = vao * 1000 // 10 ** 6
m = re.search(r"co_hook_ra_co_dinh: (-?\d+) (-?\d+)", khoi("HOA_HONG"))
print("ra_co_dinh 5 B: pool can", vao, " hoa_hong", hh2, " nguoi doi tra", vao + hh2, " khop_v4:", -(vao + hh2) == int(m.group(1)) and hh2 == doc("HOA_HONG", "hook_them_A"))

print("\nLENH_GIOI_HAN  (hai lenh ban A, L = 1000 moi lenh, tren [60, 120) va [600, 660))")
p = pool(3000)
gui = []
for ten, t in (("lenh1", 60), ("lenh2", 600)):
    sa, sb = v.get_sqrt_ratio_at_tick(t), v.get_sqrt_ratio_at_tick(t + 60)
    gui.append(v.get_amount0_delta(sa, sb, 1000 * E18, True))
    p.sua(ten, t, t + 60, 1000 * E18)
print("gui_A: lenh 1", gui[0], f"({tp(gui[0])})", " lenh 2", gui[1], f"({tp(gui[1])})", " khop_v4:", sum(gui) == doc("LENH_GIOI_HAN", "alice_gui_A_hai_lenh"))
p.swap(False, 4 * E18)
print("sau_doi_4_B: tick", p.tick, " (lenh 1 can tick >= 120)")
p.swap(False, 8 * E18)
print("sau_doi_them_8_B: tick", p.tick)
vt = p.sua("lenh1", 60, 120, 0)
goc1 = v.get_amount1_delta(v.get_sqrt_ratio_at_tick(60), v.get_sqrt_ratio_at_tick(120), 1000 * E18, False)
print("lenh_1: goc", goc1, f"({tp(goc1)} B)", " phi", vt["no"][1], f"({tp(vt['no'][1])} B)", " tong", goc1 + vt["no"][1],
      " khop_v4:", goc1 + vt["no"][1] == doc("LENH_GIOI_HAN", "lenh_1_nhan_B"))
print("gia_ban_trung_binh_lenh_1 =", f"{(goc1 + vt['no'][1]) / gui[0]:.6f}", "B cho moi A;  gia tai tick 60:", f"{1.0001 ** 60:.6f}", " tick 120:", f"{1.0001 ** 120:.6f}")
tra2 = v.get_amount0_delta(v.get_sqrt_ratio_at_tick(600), v.get_sqrt_ratio_at_tick(660), 1000 * E18, False)
print("huy_lenh_2: tra lai", tra2, " khop_v4:", tra2 == doc("LENH_GIOI_HAN", "alice_nhan_lai_A_tu_lenh_2"), " (it hon luc gui", gui[1] - tra2, "don vi do lam tron)")

print("\nPHI_RUT  (hook lay 1% cua moi luong duong ma nguoi goi sap nhan)")
p = pool(3000)
p.swap(True, 10 * E18)
vt = p.sua("nen", -887220, 887220, 0)
phi0 = vt["no"][0]
m = re.search(r"thu_phi: (-?\d+) (-?\d+)", khoi("PHI_RUT"))
print("thu_phi: phi cua vi the", phi0, " hook", phi0 // 100, " nguoi goi", phi0 - phi0 // 100,
      " khop_v4:", phi0 - phi0 // 100 == int(m.group(1)) and phi0 // 100 == doc("PHI_RUT", "hook_giu_A_sau_thu_phi"))
sa, sb = v.get_sqrt_ratio_at_tick(-887220), v.get_sqrt_ratio_at_tick(887220)
g0 = v.get_amount0_delta(p.s, sb, 1000 * E18, False)
g1 = v.get_amount1_delta(sa, p.s, 1000 * E18, False)
m = re.search(r"rut_het: (-?\d+) (-?\d+)", khoi("PHI_RUT"))
print("rut_het: vi the tra", g0, g1, " hook", g0 // 100, g1 // 100, " nguoi goi", g0 - g0 // 100, g1 - g1 // 100,
      " khop_v4:", g0 - g0 // 100 == int(m.group(1)) and g1 - g1 // 100 == int(m.group(2))
      and g1 // 100 == doc("PHI_RUT", "hook_giu_B") and g0 // 100 + phi0 // 100 == doc("PHI_RUT", "hook_giu_A"))

print("\nTI_GIA_CO_DINH  (hook nhan luong duoc neu, cap dung bang ay cua loai tien kia)")
m1 = re.search(r"vao_co_dinh_10_A: (-?\d+) (-?\d+)", khoi("TI_GIA_CO_DINH"))
m2 = re.search(r"ra_co_dinh_3_A: (-?\d+) (-?\d+)", khoi("TI_GIA_CO_DINH"))
print("vao 10 A:", m1.group(1), m1.group(2), "  ra 3 A:", m2.group(1), m2.group(2),
      " dung_1_doi_1:", int(m1.group(1)) == -int(m1.group(2)) == -10 * E18 and int(m2.group(1)) == -int(m2.group(2)) == 3 * E18)
print("kho_hook: A", doc("TI_GIA_CO_DINH", "kho_A_cua_hook") // E18, " B", doc("TI_GIA_CO_DINH", "kho_B_cua_hook") // E18,
      " dung:", doc("TI_GIA_CO_DINH", "kho_A_cua_hook") == 1007 * E18 and doc("TI_GIA_CO_DINH", "kho_B_cua_hook") == 993 * E18)

print("\nGAS  (lenh doi 10 A; so cua chuoi thu)")
g0 = doc("GAS_KHONG_HOOK", "gas_khong_hook")
for ten, nhan in (("GAS_KHONG_HOOK", "gas_khong_hook"), ("GAS_PHI_THEO_CO", "gas_phi_theo_co"), ("GAS_HOA_HONG", "gas_hoa_hong")):
    g = doc(ten, nhan)
    print(f"{nhan:>16} {g}  (+{g - g0})")

print("\nHOOK_HONG  (du lieu loi WrappedError theo ERC-7751)")
dl = chuoi("HOOK_HONG", "du_lieu_loi")[2:]
print("bo_chon", "0x" + dl[:8], " = keccak('WrappedError(address,bytes4,bytes,bytes)')[:4]:",
      keccak("WrappedError(address,bytes4,bytes,bytes)")[:10] == "0x" + dl[:8])
tu = [dl[8 + 64 * i: 8 + 64 * (i + 1)] for i in range((len(dl) - 8) // 64)]
print("target 0x" + tu[0][24:], " selector 0x" + tu[1][:8], "(beforeSwap:", keccak("beforeSwap(address,(address,address,uint24,int24,address),(bool,int256,uint160),bytes)")[:10] + ")")
n = int(tu[4], 16)
ly_do = dl[8 + 64 * 5: 8 + 64 * 5 + 2 * n]
print("ly_do", n, "byte: 0x" + ly_do, " (TuChoi(uint256):", keccak("TuChoi(uint256)")[:10], " tham so", int(ly_do[8:], 16), ")")
k = 5 + (n + 31) // 32
print("ngu_canh 0x" + tu[k + 1][:8], " (HookCallFailed():", keccak("HookCallFailed()")[:10] + ")")
