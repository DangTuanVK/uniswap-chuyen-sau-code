"""Tính lại các con số của chương 11 và so với các reactor UniswapX thật.

Đọc ch11/ket-qua/uniswapx.txt (do `forge test` in ra). Chạy từ thư mục code/:

    python ch11/doi_chieu.py > ch11/ket-qua/doi-chieu.txt
"""
import json, re, sys
sys.path.insert(0, "thuvien")
from bam import keccak, tu, h, khoi_phuc, dia_chi, nhan, G

E18 = 10 ** 18
T0 = 1_800_000_000
NHAT_KY = open("ch11/ket-qua/uniswapx.txt", encoding="utf8").read()


def khoi(ten):
    return NHAT_KY.split("\n  " + ten + "\n", 1)[1].split("[PASS]", 1)[0]


def doc(ten_khoi, ten, lan=0):
    return int(re.findall(r"\b" + ten + r" (-?\d+)", khoi(ten_khoi))[lan])


def chuoi(ten_khoi, ten, lan=0):
    return re.findall(r"\b" + ten + r" (\S+)", khoi(ten_khoi))[lan]


def dc(ten_khoi, ten):
    return tu(int(chuoi(ten_khoi, ten), 16))


# ---------------------------------------------------------------- 1. mã băm và chữ ký của lệnh Dutch
K = "KY"
print("KY  (lenh Dutch: Alice ban 10 A, doi 20 B giam ve 19 B trong 100 giay)")
KIEU_INFO = b"OrderInfo(address reactor,address swapper,uint256 nonce,uint256 deadline,address additionalValidationContract,bytes additionalValidationData)"
KIEU_RA = b"DutchOutput(address token,uint256 startAmount,uint256 endAmount,address recipient)"
KIEU_LENH = b"DutchOrder(OrderInfo info,uint256 decayStartTime,uint256 decayEndTime,address inputToken,uint256 inputStartAmount,uint256 inputEndAmount,DutchOutput[] outputs)"
KIEU_QUYEN = b"TokenPermissions(address token,uint256 amount)"
kieu_nc = b"DutchOrder witness)" + KIEU_LENH + KIEU_RA + KIEU_INFO + KIEU_QUYEN
dong = [x for x in khoi(K).split("\n") if "kieu_nhan_chung" in x][0].split("kieu_nhan_chung ", 1)[1]
print("chuoi_kieu_nhan_chung:", len(kieu_nc), "ky tu;  khop hop dong:", kieu_nc.decode() == dong)
bam_info = keccak(keccak(KIEU_INFO) + dc(K, "reactor") + dc(K, "alice") + tu(1) + tu(T0 + 200) + tu(0) + keccak(b""))
print("bam_info", h(bam_info), " khop:", h(bam_info) == chuoi(K, "bam_info"))
bam_mot = keccak(keccak(KIEU_RA) + dc(K, "tokenB") + tu(20 * E18) + tu(19 * E18) + dc(K, "alice"))
bam_ra = keccak(bam_mot)
print("bam_dau_ra", h(bam_ra), " khop:", h(bam_ra) == chuoi(K, "bam_dau_ra"))
bam_lenh = keccak(keccak(KIEU_LENH + KIEU_RA + KIEU_INFO) + bam_info + tu(T0) + tu(T0 + 100) + dc(K, "tokenA") + tu(10 * E18) + tu(10 * E18) + bam_ra)
print("bam_lenh", h(bam_lenh), " khop:", h(bam_lenh) == chuoi(K, "bam_lenh"))
mien = keccak(keccak(b"EIP712Domain(string name,uint256 chainId,address verifyingContract)") + keccak(b"Permit2") + tu(doc(K, "chainid")) + dc(K, "permit2"))
print("domain_separator khop:", h(mien) == chuoi(K, "domain_separator"))
kieu_day_du = b"PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline," + kieu_nc
bam_quyen = keccak(keccak(KIEU_QUYEN) + dc(K, "tokenA") + tu(10 * E18))
bam_permit = keccak(keccak(kieu_day_du) + bam_quyen + dc(K, "reactor") + tu(1) + tu(T0 + 200) + bam_lenh)
digest = keccak(b"\x19\x01" + mien + bam_permit)
print("digest", h(digest), " khop:", h(digest) == chuoi(K, "digest"))
alice = dia_chi(nhan(0xA11CE, G))
nguoi_ky = khoi_phuc(digest, doc(K, "v"), int(chuoi(K, "r"), 16), int(chuoi(K, "s"), 16))
print("nguoi_ky_khoi_phuc", nguoi_ky, " la_alice:", nguoi_ky == alice)
print("do_dai_lenh_ma_hoa", doc(K, "do_dai_lenh_ma_hoa"), "byte =", doc(K, "do_dai_lenh_ma_hoa") // 32, "tu")

# ---------------------------------------------------------------- 2. phân rã tuyến tính
print("\nPHAN_RA  (dau_ra(t) = 20 - floor(1 * t / 100), t tinh tu decayStartTime)")
ok = True
for t, ra in re.findall(r"t (\d+) dau_vao \d+ dau_ra (\d+)", khoi("PHAN_RA")):
    t = int(t)
    tinh = 20 * E18 if t <= 0 else 19 * E18 if t >= 100 else 20 * E18 - (E18 * t) // 100
    ok &= tinh == int(ra)
    print(f"t = {t:3d}: {tinh / E18:.2f} B")
print("khop:", ok)

# ---------------------------------------------------------------- 3. khớp qua pool v2
K = "KHOP_QUA_POOL"
print("\nKHOP_QUA_POOL  (pool v2: 1000 A, 2000 B)")
b = 10 * E18 * 997 * 2000 * E18 // (1000 * E18 * 1000 + 10 * E18 * 997)
print("pool_doi_10_A_duoc", b, f"({b / E18:.6f} B)")
t_hoa_von = next(t for t in range(0, 101) if 20 * E18 - (E18 * t) // 100 <= b)
print("giay_dau_tien_khop_duoc", t_hoa_von, " luong_doi_khi_do", (20 * E18 - (E18 * t_hoa_von) // 100) / E18)
loi = b - (20 * E18 - (E18 * 26) // 100)
print("loi_cua_nguoi_khop_tai_t_26", loi, f"({loi / E18:.6f} B)", " khop:", loi == doc(K, "nguoi_khop_loi_B"))
print("gia_tri_tuyet_doi: alice nhan", doc(K, "t_26_alice_nhan_B") / E18, "B; ban thang vao pool se nhan", f"{b / E18:.6f}", "B truoc phi gas")

# ---------------------------------------------------------------- 4. các kiểu lệnh khác
print("\nDOC_QUYEN")
print("vuot_quyen_100_phan_van: 20 * 10100 / 10000 =", 20 * E18 * 10100 // 10000, " khop:", 20 * E18 * 10100 // 10000 == doc("DOC_QUYEN", "carol_vuot_quyen_alice_nhan_B"))
print("t_80 (phan ra bat dau tu t = 30): 20 - 50/100 =", (20 * E18 - E18 * 50 // 100) / E18, " khop:", 20 * E18 - E18 * 50 // 100 == doc("DOC_QUYEN", "carol_sau_doc_quyen_t_80_alice_nhan_B"))

print("\nDONG_KY")
print("muc_dau_sau_dong_ky 19.9;  alice nhan", doc("DONG_KY", "bob_khop_alice_nhan_B") / E18)
tinh = 195 * E18 // 10 - (E18 // 2) * 10 // 100
print("dong_ky_0, t = 40: 19.5 - 0.5 * 10 / 100 =", tinh / E18, " khop:", tinh == doc("DONG_KY", "dong_ky_0_t_40_dau_ra"))

print("\nUU_TIEN  (dau_ra = 19.5 * (1e7 + (phi_uu_tien - 1000) * 1) / 1e7, lam tron len)")
ok = True
for phi, ra in re.findall(r"phi_uu_tien (\d+) dau_ra (\d+)", khoi("UU_TIEN")):
    vuot = max(int(phi) - 1000, 0)
    tinh = -(-(195 * E18 // 10) * (10 ** 7 + vuot) // 10 ** 7)
    ok &= tinh == int(ra)
    print(f"phi uu tien {int(phi):6d} wei: vuot nen {vuot:6d}, dau ra {tinh / E18:.4f} B")
print("khop:", ok)

print("\nPHI_GIAO_THUC")
phi = 195 * E18 // 10 * 5 // 10000
print("5_phan_van_cua_19.5_B", phi, " khop:", phi == doc("PHI_GIAO_THUC", "quy_nhan_B") and 195 * E18 // 10 + phi == doc("PHI_GIAO_THUC", "bob_tra_B"))

print("\nKHOP_HAI_LENH")
print("du_A", 10 * E18 - 99 * E18 // 10, " du_B", 20 * E18 - 195 * E18 // 10,
      " khop:", 10 * E18 - 99 * E18 // 10 == doc("KHOP_HAI_LENH", "nguoi_khop_loi_A") and 20 * E18 - 195 * E18 // 10 == doc("KHOP_HAI_LENH", "nguoi_khop_loi_B"))

print("\nKICH_CO  (ma chay, byte)")
for ten in ("DutchOrderReactor", "ExclusiveDutchOrderReactor", "V2DutchOrderReactor", "LimitOrderReactor", "PriorityOrderReactor", "OrderQuoter"):
    ma = json.load(open(f"out/{ten}.sol/{ten}.json"))["deployedBytecode"]["object"]
    print(f"{ten} {(len(ma) - 2) // 2}")
print("gas_khop_truc_tiep", doc("KHOP_TRUC_TIEP", "gas_khop_truc_tiep"), " gas_khop_qua_pool", doc("KHOP_QUA_POOL", "gas_khop_qua_pool"))

# ---------------------------------------------------------------- số liệu cho các bài toán có lời giải
print("\nBAI_TOAN_1  (lam tron: dau ra 1007 -> 1000 wei va luong vao 1000 -> 1007 wei trong 100 giay, t = 33)")
print("dau_ra", 1007 - (7 * 33) // 100, "  luong_vao", 1000 + -(-(7 * 33) // 100), "  gia tri chinh xac cua phan thay doi:", 7 * 33 / 100)

print("\nBAI_TOAN_2  (hai nguoi khop, moi nguoi ton 0.02 B tien gas)")
for ten, nguon in (("kho rieng", 199 * E18 // 10), ("pool v2", b)):
    nguong = nguon - 2 * E18 // 100
    t = next(t for t in range(0, 101) if 20 * E18 - (E18 * t) // 100 <= nguong)
    print(f"{ten}: nguon {nguon / E18:.6f} B, nguong {nguong / E18:.6f} B, giay dau tien co lai {t}, lenh doi {(20 * E18 - (E18 * t) // 100) / E18:.2f} B")

print("\nBAI_TOAN_3  (lenh uu tien 19.5 B, he so 1, nen 1000 wei; nguoi khop lay B tu pool)")
y = 195 * E18 // 10
p = next(p for p in range(200000, 0, -1) if -(-y * (10 ** 7 + p) // 10 ** 7) <= b)
ra = -(-y * (10 ** 7 + p) // 10 ** 7)
print("phi_vuot_nen_lon_nhat_con_lai", p, " phi_uu_tien_cua_giao_dich", p + 1000, " dau_ra", ra, f"({ra / E18:.6f} B)", " loi_con_lai", b - ra)

print("\nBAI_TOAN_4  (hai dau ra 19.5 va 0.05 B; vuot quyen 100 phan van; phi giao thuc 5 phan van)")
ra1, ra2 = -(-y * 10100 // 10000), -(-(5 * E18 // 100) * 10100 // 10000)
phi_toi_da = (ra1 + ra2) * 5 // 10000
print("sau_vuot_quyen", ra1 / E18, ra2 / E18, " phi_toi_da", phi_toi_da, f"({phi_toi_da / E18:.8f} B)", " tong_nguoi_khop_tra", (ra1 + ra2 + phi_toi_da) / E18)
print("khong_vuot_quyen: phi_toi_da", (y + 5 * E18 // 100) * 5 // 10000 / E18, " tong", (y + 5 * E18 // 100 + (y + 5 * E18 // 100) * 5 // 10000) / E18)
