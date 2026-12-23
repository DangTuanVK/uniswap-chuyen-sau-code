"""Bản Python của các thư viện số học v3-core, dùng số nguyên có độ dài tùy ý.

Mỗi hàm chép lại từng bước của hàm Solidity cùng tên (TickMath, FullMath, SqrtPriceMath, SwapMath,
TickBitmap) để đối chiếu kết quả với hợp đồng. Hằng số của TickMath được đọc từ tệp nguồn ở
../code-uniswap/v3-core, không gõ lại. Dùng từ thư mục code/:

    import sys; sys.path.insert(0, "thuvien"); import v3toan
"""
import re

Q96, Q128 = 1 << 96, 1 << 128
MAX256 = (1 << 256) - 1
_NGUON = open("../code-uniswap/v3-core/contracts/libraries/TickMath.sol", encoding="utf8").read()
HANG = {1: int(re.search(r"absTick & 0x1 != 0 \? (0x[0-9a-f]+)", _NGUON).group(1), 16)}
for _m in re.finditer(r"absTick & (0x[0-9a-f]+) != 0\) ratio = \(ratio \* (0x[0-9a-f]+)\) >> 128", _NGUON):
    HANG[int(_m.group(1), 16)] = int(_m.group(2), 16)
K = int(re.search(r"log_2 \* (\d+);", _NGUON).group(1))
THAP = int(re.search(r"log_sqrt10001 - (\d+)\)", _NGUON).group(1))
CAO = int(re.search(r"log_sqrt10001 \+ (\d+)\)", _NGUON).group(1))
MIN_TICK, MAX_TICK = -887272, 887272
MIN_SQRT_RATIO = 4295128739
MAX_SQRT_RATIO = 1461446703485210103287273052203988822378723970342


def get_sqrt_ratio_at_tick(tick):
    a = abs(tick)
    assert a <= MAX_TICK
    ratio = HANG[1] if a & 1 else Q128
    for bit in sorted(HANG)[1:]:
        if a & bit:
            ratio = (ratio * HANG[bit]) >> 128
    if tick > 0:
        ratio = MAX256 // ratio
    return (ratio >> 32) + (1 if ratio % (1 << 32) else 0)


def get_tick_at_sqrt_ratio(s):
    assert MIN_SQRT_RATIO <= s < MAX_SQRT_RATIO
    ratio = s << 32
    msb = ratio.bit_length() - 1
    r = ratio >> (msb - 127) if msb >= 128 else ratio << (127 - msb)
    log_2 = (msb - 128) << 64
    for i in range(63, 49, -1):
        r = (r * r) >> 127
        f = r >> 128
        log_2 |= f << i
        r >>= f
    thap, cao = (log_2 * K - THAP) >> 128, (log_2 * K + CAO) >> 128
    return thap if thap == cao else (cao if get_sqrt_ratio_at_tick(cao) <= s else thap)


def mul_div(a, b, d):
    return a * b // d


def mul_div_up(a, b, d):
    return -(-a * b // d)


def div_up(a, b):
    return -(-a // b)


def get_amount0_delta(sa, sb, L, len_):
    if sa > sb:
        sa, sb = sb, sa
    n1, n2 = L << 96, sb - sa
    return div_up(mul_div_up(n1, n2, sb), sa) if len_ else mul_div(n1, n2, sb) // sa


def get_amount1_delta(sa, sb, L, len_):
    if sa > sb:
        sa, sb = sb, sa
    return mul_div_up(L, sb - sa, Q96) if len_ else mul_div(L, sb - sa, Q96)


def next_from_amount0_up(s, L, amount, them):
    if amount == 0:
        return s
    n1 = L << 96
    if them:
        product = amount * s
        if product <= MAX256 and n1 + product <= MAX256:
            return mul_div_up(n1, s, n1 + product)
        return div_up(n1, n1 // s + amount)
    product = amount * s
    assert product <= MAX256 and n1 > product
    return mul_div_up(n1, s, n1 - product)


def next_from_amount1_down(s, L, amount, them):
    if them:
        return s + (amount << 96) // L
    q = div_up(amount << 96, L)
    assert s > q
    return s - q


def next_from_input(s, L, vao, zero_for_one):
    return next_from_amount0_up(s, L, vao, True) if zero_for_one else next_from_amount1_down(s, L, vao, True)


def next_from_output(s, L, ra, zero_for_one):
    return next_from_amount1_down(s, L, ra, False) if zero_for_one else next_from_amount0_up(s, L, ra, False)


def compute_swap_step(s, s_dich, L, con_lai, phi):
    """SwapMath.computeSwapStep. Trả về (căn giá mới, lượng vào, lượng ra, phí)."""
    zfo = s >= s_dich
    exact_in = con_lai >= 0
    vao = ra = 0
    if exact_in:
        tru_phi = mul_div(con_lai, 10**6 - phi, 10**6)
        vao = get_amount0_delta(s_dich, s, L, True) if zfo else get_amount1_delta(s, s_dich, L, True)
        s_moi = s_dich if tru_phi >= vao else next_from_input(s, L, tru_phi, zfo)
    else:
        ra = get_amount1_delta(s_dich, s, L, False) if zfo else get_amount0_delta(s, s_dich, L, False)
        s_moi = s_dich if -con_lai >= ra else next_from_output(s, L, -con_lai, zfo)
    toi = s_dich == s_moi
    if zfo:
        vao = vao if toi and exact_in else get_amount0_delta(s_moi, s, L, True)
        ra = ra if toi and not exact_in else get_amount1_delta(s_moi, s, L, False)
    else:
        vao = vao if toi and exact_in else get_amount1_delta(s, s_moi, L, True)
        ra = ra if toi and not exact_in else get_amount0_delta(s, s_moi, L, False)
    if not exact_in and ra > -con_lai:
        ra = -con_lai
    if exact_in and s_moi != s_dich:
        phi_buoc = con_lai - vao
    else:
        phi_buoc = mul_div_up(vao, phi, 10**6 - phi)
    return s_moi, vao, ra, phi_buoc


class Bitmap:
    """TickBitmap: mỗi từ 256 bit ghi trạng thái của 256 tick đã chia cho khoảng cách tick."""

    def __init__(self, khoang_cach):
        self.tu, self.kc = {}, khoang_cach

    @staticmethod
    def vi_tri(nen):
        return nen >> 8, nen % 256

    def lat(self, tick):
        assert tick % self.kc == 0
        w, b = self.vi_tri(tick // self.kc)
        self.tu[w] = self.tu.get(w, 0) ^ (1 << b)

    def ke_tiep(self, tick, lte):
        """nextInitializedTickWithinOneWord. Trả về (tick, đã khởi tạo?)."""
        nen = tick // self.kc  # phép chia của Python đã làm tròn về âm vô cùng
        if lte:
            w, b = self.vi_tri(nen)
            che = self.tu.get(w, 0) & ((1 << b) - 1 + (1 << b))
            if che:
                return (nen - (b - (che.bit_length() - 1))) * self.kc, True
            return (nen - b) * self.kc, False
        w, b = self.vi_tri(nen + 1)
        che = self.tu.get(w, 0) & ~((1 << b) - 1) & MAX256
        if che:
            thap = (che & -che).bit_length() - 1
            return (nen + 1 + (thap - b)) * self.kc, True
        return (nen + 1 + (255 - b)) * self.kc, False


class Pool:
    """Phần trạng thái của UniswapV3Pool mà một lệnh đổi dùng tới (không có oracle)."""

    def __init__(self, phi, khoang_cach, sqrt_gia):
        self.phi, self.kc = phi, khoang_cach
        self.s, self.tick, self.L = sqrt_gia, get_tick_at_sqrt_ratio(sqrt_gia), 0
        self.net, self.gross, self.bitmap = {}, {}, Bitmap(khoang_cach)
        self.fg0 = self.fg1 = 0
        self.mau_gt0 = self.mau_gt1 = 0  # mẫu số phí giao thức của từng token (0: tắt)
        self.phi_gt0 = self.phi_gt1 = 0  # phí giao thức chưa rút

    def qua_tick(self, tick, fg0, fg1):
        """Được gọi khi một lệnh đổi đi qua tick đã khởi tạo; lớp con ghi phí bên ngoài ở đây."""

    def nap(self, duoi, tren, L):
        for t, dau in ((duoi, 1), (tren, -1)):
            if self.gross.get(t, 0) == 0:
                self.bitmap.lat(t)
            self.gross[t] = self.gross.get(t, 0) + L
            self.net[t] = self.net.get(t, 0) + dau * L
        if duoi <= self.tick < tren:
            self.L += L

    def swap(self, zero_for_one, luong, gioi_han=None, nhat_ky=None):
        """UniswapV3Pool.swap. Trả về (amount0, amount1) theo quy ước dấu của pool."""
        if gioi_han is None:
            gioi_han = MIN_SQRT_RATIO + 1 if zero_for_one else MAX_SQRT_RATIO - 1
        exact_in = luong > 0
        con_lai, tinh = luong, 0
        s, tick, L = self.s, self.tick, self.L
        fg = self.fg0 if zero_for_one else self.fg1
        mau_gt, phi_gt = (self.mau_gt0 if zero_for_one else self.mau_gt1), 0
        while con_lai != 0 and s != gioi_han:
            dau = s
            ke, init = self.bitmap.ke_tiep(tick, zero_for_one)
            ke = max(MIN_TICK, min(MAX_TICK, ke))
            s_ke = get_sqrt_ratio_at_tick(ke)
            dich = gioi_han if (s_ke < gioi_han if zero_for_one else s_ke > gioi_han) else s_ke
            s, vao, ra, phi = compute_swap_step(s, dich, L, con_lai, self.phi)
            if exact_in:
                con_lai -= vao + phi
                tinh -= ra
            else:
                con_lai += ra
                tinh += vao + phi
            if mau_gt:
                phan_gt = phi // mau_gt
                phi -= phan_gt
                phi_gt += phan_gt
            if L > 0:
                fg = (fg + mul_div(phi, Q128, L)) % (1 << 256)
            if nhat_ky is not None:
                nhat_ky.append(dict(tick_ke=ke, init=init, L=L, sqrt_dau=dau, sqrt_cuoi=s, vao=vao, phi=phi, ra=ra, cham=s == s_ke))
            if s == s_ke:
                if init:
                    self.qua_tick(ke, fg if zero_for_one else self.fg0, self.fg1 if zero_for_one else fg)
                    L += -self.net[ke] if zero_for_one else self.net[ke]
                tick = ke - 1 if zero_for_one else ke
            elif s != dau:
                tick = get_tick_at_sqrt_ratio(s)
        self.s, self.tick, self.L = s, tick, L
        if zero_for_one:
            self.fg0, self.phi_gt0 = fg, self.phi_gt0 + phi_gt
        else:
            self.fg1, self.phi_gt1 = fg, self.phi_gt1 + phi_gt
        return (luong - con_lai, tinh) if zero_for_one == exact_in else (tinh, luong - con_lai)


class PoolViThe(Pool):
    """Pool kèm kế toán phí theo vị thế: feeGrowthOutside của từng tick (Tick.update, Tick.cross,
    Tick.getFeeGrowthInside) và các trường của Position.Info (Position.update)."""

    def __init__(self, phi, khoang_cach, sqrt_gia):
        super().__init__(phi, khoang_cach, sqrt_gia)
        self.fo, self.vi_the = {}, {}

    def qua_tick(self, tick, fg0, fg1):
        o0, o1 = self.fo[tick]
        self.fo[tick] = ((fg0 - o0) & MAX256, (fg1 - o1) & MAX256)

    def phi_trong(self, duoi, tren):
        """Tick.getFeeGrowthInside: mọi phép trừ lấy theo modulo 2^256 như Solidity 0.7."""
        kq = []
        for k, fg in enumerate((self.fg0, self.fg1)):
            b = self.fo[duoi][k] if self.tick >= duoi else (fg - self.fo[duoi][k]) & MAX256
            a = self.fo[tren][k] if self.tick < tren else (fg - self.fo[tren][k]) & MAX256
            kq.append((fg - b - a) & MAX256)
        return kq

    def sua(self, chu, duoi, tren, dL):
        """_updatePosition với thay đổi thanh khoản dL (0: chỉ tính phí). Trả về vị thế."""
        if dL:
            for t, dau in ((duoi, 1), (tren, -1)):
                truoc = self.gross.get(t, 0)
                if truoc == 0:
                    self.fo[t] = (self.fg0, self.fg1) if t <= self.tick else (0, 0)
                self.gross[t] = truoc + dL
                self.net[t] = self.net.get(t, 0) + dau * dL
                if (truoc == 0) != (self.gross[t] == 0):
                    self.bitmap.lat(t)
        fi = self.phi_trong(duoi, tren)
        vt = self.vi_the.setdefault((chu, duoi, tren), dict(L=0, fi=[0, 0], no=[0, 0]))
        if dL == 0:
            assert vt["L"] > 0, "NP"
        for k in (0, 1):
            vt["no"][k] += mul_div((fi[k] - vt["fi"][k]) & MAX256, vt["L"], Q128) % (1 << 128)
        vt["L"], vt["fi"] = vt["L"] + dL, fi
        if dL < 0:
            for t in (duoi, tren):
                if self.gross[t] == 0:
                    del self.gross[t], self.net[t], self.fo[t]
        if dL and duoi <= self.tick < tren:
            self.L += dL
        return vt
