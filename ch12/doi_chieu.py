"""Tính lại các con số của chương 12 và so với kết quả các phép thử.

Đọc các tệp trong ch12/ket-qua/. Chạy từ thư mục code/:

    python ch12/doi_chieu.py > ch12/ket-qua/doi-chieu.txt
"""
import re

E18 = 10 ** 18


def doc(tep, ten, lan=0):
    s = open("ch12/ket-qua/" + tep, encoding="utf8").read()
    return int(re.findall(r"\b" + ten + r" (-?\d+)", s)[lan])


def ra_v2(vao, rVao, rRa):
    """Lượng ra của một lệnh đổi v2 với phí 0,3%."""
    return (vao * 997 * rRa) // (rVao * 1000 + vao * 997)


# ---------------------------------------------------------------- TOB-UNI-005 (v3, trước khi sửa)
print("TOB_UNI_005  (pool v3 ở commit e401f66a, trước bản sửa a4fb75c)")
rut = doc("truoc-khi-sua.txt", "eve_rut_token1_khong_tra_gi")
print("Eve rút token1 mà không trả gì:", rut, f"({rut / E18:.6f})")
print("  bằng gần hết dự trữ token1 của pool; phép kiểm 'IIA' đảo chiều cho qua")
dung = doc("truoc-khi-sua.txt", "tra_dung_10_nhan_token1")
print("Người trả đúng 10 vẫn nhận:", dung, "— mọi phép thử bình thường đều qua, nên lỗi khó lộ")

# ---------------------------------------------------------------- UniswapX v1 (double fill)
print("\nUNISWAPX_V1  (reactor v1.0.0, kiểm kết quả bằng số dư)")
tra = doc("truoc-khi-sua.txt", "nguoi_khop_tra_B", 0)      # khớp thường
tra_tc = doc("truoc-khi-sua.txt", "nguoi_khop_tra_B", 1)   # tấn công
print("Khớp hai lệnh đúng cách, người khớp trả B:", tra, f"({tra / E18:.0f})")
print("Dùng một nguồn B cho hai lệnh, người khớp chỉ trả:", tra_tc, f"({tra_tc / E18:.0f})")
print("  Alice nhận 19 thay vì 38 B dù hai lệnh đều báo 'đã khớp'; chênh", (tra - tra_tc) / E18, "B")
sau = doc("kiem-toan.txt", "co_38_B_alice_nhan_B")
print("Bản v2.1.0: ý đồ cũ cần đủ 38 B cho hai lần transferFrom; Alice nhận", sau / E18, "B")

# ---------------------------------------------------------------- sandwich (v2)
print("\nSANDWICH  (pool v2: 1000 A, 1000 B; phí 0,3%)")
r0 = r1 = 1000 * E18
khong_kep = ra_v2(100 * E18, r0, r1)
print("Nạn nhân đổi 100 A, không bị kẹp nhận:", khong_kep, f"({khong_kep / E18:.6f} B)",
      " khớp:", khong_kep == doc("thao-tung.txt", "nan_nhan_nhan_neu_khong_bi_kep"))
kep_mua = ra_v2(500 * E18, r0, r1)
r0b, r1b = r0 + 500 * E18, r1 - kep_mua
bi_kep = ra_v2(100 * E18, r0b, r1b)
print("Kẻ kẹp mua trước 500 A được:", kep_mua, f"({kep_mua / E18:.6f} B)")
print("Nạn nhân khi đó nhận:", bi_kep, f"({bi_kep / E18:.6f} B)",
      " khớp:", bi_kep == doc("thao-tung.txt", "nan_nhan_thuc_nhan"))
print("Nạn nhân mất vì bị kẹp:", khong_kep - bi_kep, f"({(khong_kep - bi_kep) / E18:.6f} B)",
      " khớp:", khong_kep - bi_kep == doc("thao-tung.txt", "nan_nhan_mat_vi_bi_kep"))
r0c, r1c = r0b + 100 * E18, r1b - bi_kep
kep_ban = ra_v2(kep_mua, r1c, r0c)   # bán B lại lấy A
loi = kep_ban - 500 * E18
print("Kẻ kẹp bán lại B được:", kep_ban, f"({kep_ban / E18:.6f} A)")
print("Lãi của kẻ kẹp:", loi, f"({loi / E18:.6f} A)",
      " khớp:", loi == doc("thao-tung.txt", "ke_kep_lai_A"))
print("  Phần nạn nhân mất xấp xỉ phần kẻ kẹp lãi cộng phí trả cho pool")

# ---------------------------------------------------------------- TWAP
print("\nTWAP  (price0CumulativeLast, dịch 112 bit để ra giá)")
print("100 giây ở giá 1 cộng vào tích lũy:", doc("thao-tung.txt", "tich_luy_sau_100s_gia_1"), "(= 100 * 1)")
print("Đẩy giá rồi đảo trong cùng khối cộng:", doc("thao-tung.txt", "tich_luy_day_gia_roi_dao_cung_khoi"), "(timeElapsed = 0)")
print("10 giây ở giá cao cộng:", doc("thao-tung.txt", "tich_luy_sau_10s_o_gia_cao"), "(= 10 * giá cao ~15,9)")

# ---------------------------------------------------------------- bất biến v2
print("\nBAT_BIEN  (giá trị một LP = r0*r1/totalSupply^2)")
print("Sau 50 lệnh đổi, giá trị một LP trên giá trị đầu (phần nghìn):", doc("bat-bien.txt", "gia_tri_mot_LP_cuoi_tren_dau_phan_nghin"),
      "— phí làm nó chỉ tăng; bộ invariant 200x50 bước không tìm được phản ví dụ")

# ---------------------------------------------------------------- giá tức thời
print("\nGIA_TUC_THOI")
g0 = doc("thao-tung.txt", "gia_dau")
g1 = doc("thao-tung.txt", "gia_sau_khi_doi_1000_A")
print(f"Giá B cho 1 A: {g0 / E18:.6f} -> {g1 / E18:.6f} chỉ bằng một lệnh đổi; nguồn giá tức thời tin được giá này")

# ---------------------------------------------------------------- token thu phí
print("\nTOKEN_THU_PHI  (phí 1% khi chuyển)")
gui = 100 * E18
nhan_pool = gui - gui // 100
print("Gửi 100 token phí, pool nhận sau phí:", nhan_pool / E18, "— pool đo bằng chênh lệch số dư nên dùng 99, không phải 100")
print("Dự trữ token phí sau khi nạp 1000 qua transfer:", (1000 * E18 - 1000 * E18 // 100) / E18, "(mất 1% phí chuyển)")

# ---------------------------------------------------------------- reentrancy
print("\nREENTRANCY  (kho 5 ETH của người khác + 1 ETH của kẻ tấn công)")
print("Bản unchecked (như trước 0.8): kẻ tấn công nạp 1, gọi lại 5 lần, rút", doc("reentrancy.txt","eve_co")/E18, "ETH; kho còn", doc("reentrancy.txt","kho_sau")/E18)
print("Bản -= có kiểm của 0.8 (ViDuLoi.sol): khai thác bị hủy do tràn số, kho còn", doc("reentrancy.txt","kho_van_con",0)/E18)
print("Bản sửa thứ tự (checks-effects-interactions): khai thác bị chặn, kho còn", doc("reentrancy.txt","kho_van_con",1)/E18)
