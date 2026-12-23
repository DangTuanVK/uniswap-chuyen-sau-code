// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IHooks} from "v4-core/interfaces/IHooks.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "v4-core/interfaces/callback/IUnlockCallback.sol";
import {Hooks} from "v4-core/libraries/Hooks.sol";
import {StateLibrary} from "v4-core/libraries/StateLibrary.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId} from "v4-core/types/PoolId.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {BalanceDelta, BalanceDeltaLibrary, toBalanceDelta} from "v4-core/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary, toBeforeSwapDelta} from "v4-core/types/BeforeSwapDelta.sol";

// Các hook của chương 8. Mỗi hook là một hợp đồng nhỏ, viết để đọc, chưa qua kiểm toán: không dùng
// với tài sản thật.

interface IToken {
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}

/// Lớp cơ sở: giữ địa chỉ PoolManager, kiểm địa chỉ triển khai khớp các quyền khai báo, và cài mười
/// hàm của IHooks ở dạng từ chối. Hook con chỉ viết lại những hàm mà địa chỉ của hook đăng ký.
abstract contract HookCoSo is IHooks {
    IPoolManager public immutable pm;

    error ChiPoolManager();
    error ChuaCai();

    constructor(IPoolManager _pm) {
        pm = _pm;
        Hooks.validateHookPermissions(IHooks(address(this)), quyen());
    }

    modifier chiPoolManager() {
        if (msg.sender != address(pm)) revert ChiPoolManager();
        _;
    }

    /// Các hàm hook mà hợp đồng này cài; phải khớp 14 bit thấp của địa chỉ.
    function quyen() public pure virtual returns (Hooks.Permissions memory);

    function beforeInitialize(address, PoolKey calldata, uint160) external virtual returns (bytes4) {
        revert ChuaCai();
    }

    function afterInitialize(address, PoolKey calldata, uint160, int24) external virtual returns (bytes4) {
        revert ChuaCai();
    }

    function beforeAddLiquidity(address, PoolKey calldata, IPoolManager.ModifyLiquidityParams calldata, bytes calldata)
        external
        virtual
        returns (bytes4)
    {
        revert ChuaCai();
    }

    function afterAddLiquidity(
        address,
        PoolKey calldata,
        IPoolManager.ModifyLiquidityParams calldata,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external virtual returns (bytes4, BalanceDelta) {
        revert ChuaCai();
    }

    function beforeRemoveLiquidity(address, PoolKey calldata, IPoolManager.ModifyLiquidityParams calldata, bytes calldata)
        external
        virtual
        returns (bytes4)
    {
        revert ChuaCai();
    }

    function afterRemoveLiquidity(
        address,
        PoolKey calldata,
        IPoolManager.ModifyLiquidityParams calldata,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external virtual returns (bytes4, BalanceDelta) {
        revert ChuaCai();
    }

    function beforeSwap(address, PoolKey calldata, IPoolManager.SwapParams calldata, bytes calldata)
        external
        virtual
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        revert ChuaCai();
    }

    function afterSwap(address, PoolKey calldata, IPoolManager.SwapParams calldata, BalanceDelta, bytes calldata)
        external
        virtual
        returns (bytes4, int128)
    {
        revert ChuaCai();
    }

    function beforeDonate(address, PoolKey calldata, uint256, uint256, bytes calldata) external virtual returns (bytes4) {
        revert ChuaCai();
    }

    function afterDonate(address, PoolKey calldata, uint256, uint256, bytes calldata) external virtual returns (bytes4) {
        revert ChuaCai();
    }
}

/// Hook 1: ghi lại mọi lời gọi. Đăng ký cả mười hàm, không đổi lượng nào.
contract HookGhi is HookCoSo {
    event Goi(string ten, address sender);

    uint256 public soLanGoi;

    constructor(IPoolManager _pm) HookCoSo(_pm) {}

    function quyen() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions(true, true, true, true, true, true, true, true, true, true, false, false, false, false);
    }

    function _ghi(string memory ten, address sender) internal {
        soLanGoi++;
        emit Goi(ten, sender);
    }

    function beforeInitialize(address s, PoolKey calldata, uint160) external override chiPoolManager returns (bytes4) {
        _ghi("beforeInitialize", s);
        return IHooks.beforeInitialize.selector;
    }

    function afterInitialize(address s, PoolKey calldata, uint160, int24) external override chiPoolManager returns (bytes4) {
        _ghi("afterInitialize", s);
        return IHooks.afterInitialize.selector;
    }

    function beforeAddLiquidity(address s, PoolKey calldata, IPoolManager.ModifyLiquidityParams calldata, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4)
    {
        _ghi("beforeAddLiquidity", s);
        return IHooks.beforeAddLiquidity.selector;
    }

    function afterAddLiquidity(
        address s,
        PoolKey calldata,
        IPoolManager.ModifyLiquidityParams calldata,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external override chiPoolManager returns (bytes4, BalanceDelta) {
        _ghi("afterAddLiquidity", s);
        return (IHooks.afterAddLiquidity.selector, BalanceDeltaLibrary.ZERO_DELTA);
    }

    function beforeRemoveLiquidity(address s, PoolKey calldata, IPoolManager.ModifyLiquidityParams calldata, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4)
    {
        _ghi("beforeRemoveLiquidity", s);
        return IHooks.beforeRemoveLiquidity.selector;
    }

    function afterRemoveLiquidity(
        address s,
        PoolKey calldata,
        IPoolManager.ModifyLiquidityParams calldata,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external override chiPoolManager returns (bytes4, BalanceDelta) {
        _ghi("afterRemoveLiquidity", s);
        return (IHooks.afterRemoveLiquidity.selector, BalanceDeltaLibrary.ZERO_DELTA);
    }

    function beforeSwap(address s, PoolKey calldata, IPoolManager.SwapParams calldata, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        _ghi("beforeSwap", s);
        return (IHooks.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    function afterSwap(address s, PoolKey calldata, IPoolManager.SwapParams calldata, BalanceDelta, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4, int128)
    {
        _ghi("afterSwap", s);
        return (IHooks.afterSwap.selector, 0);
    }

    function beforeDonate(address s, PoolKey calldata, uint256, uint256, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4)
    {
        _ghi("beforeDonate", s);
        return IHooks.beforeDonate.selector;
    }

    function afterDonate(address s, PoolKey calldata, uint256, uint256, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4)
    {
        _ghi("afterDonate", s);
        return IHooks.afterDonate.selector;
    }
}

/// Hook 2: phí theo cỡ lệnh. Pool phải là pool phí động. Lệnh dưới 10 đơn vị trả 0,05%, dưới 100
/// đơn vị trả 0,3%, từ 100 đơn vị trả 1%. Mức phí trả về qua beforeSwap với cờ ghi đè.
contract HookPhiTheoCo is HookCoSo {
    uint24 constant CO_GHI_DE = 0x400000; // LPFeeLibrary.OVERRIDE_FEE_FLAG

    constructor(IPoolManager _pm) HookCoSo(_pm) {}

    function quyen() public pure override returns (Hooks.Permissions memory q) {
        q.afterInitialize = true;
        q.beforeSwap = true;
    }

    function afterInitialize(address, PoolKey calldata key, uint160, int24) external override chiPoolManager returns (bytes4) {
        pm.updateDynamicLPFee(key, 3000); // mức phí lưu trong slot0, dùng khi không có giá trị ghi đè
        return IHooks.afterInitialize.selector;
    }

    function mucPhi(int256 luong) public pure returns (uint24) {
        uint256 co = luong < 0 ? uint256(-luong) : uint256(luong);
        if (co < 10e18) return 500;
        if (co < 100e18) return 3000;
        return 10000;
    }

    function beforeSwap(address, PoolKey calldata, IPoolManager.SwapParams calldata p, bytes calldata)
        external
        view
        override
        chiPoolManager
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        return (IHooks.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, mucPhi(p.amountSpecified) | CO_GHI_DE);
    }
}

/// Hook 3: hoa hồng 0,1% trên loại tiền không được nêu lượng của lệnh đổi, thu ở afterSwap.
contract HookHoaHong is HookCoSo {
    uint256 public constant HOA_HONG = 1000; // phần triệu

    constructor(IPoolManager _pm) HookCoSo(_pm) {}

    function quyen() public pure override returns (Hooks.Permissions memory q) {
        q.afterSwap = true;
        q.afterSwapReturnDelta = true;
    }

    function afterSwap(address, PoolKey calldata key, IPoolManager.SwapParams calldata p, BalanceDelta d, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4, int128)
    {
        // loại tiền được nêu lượng là currency0 khi (lượng vào cho trước) trùng (chiều 0 sang 1)
        bool neu0 = (p.amountSpecified < 0) == p.zeroForOne;
        (Currency c, int128 luong) = neu0 ? (key.currency1, d.amount1()) : (key.currency0, d.amount0());
        if (luong < 0) luong = -luong;
        uint256 phi = uint256(uint128(luong)) * HOA_HONG / 1e6;
        pm.take(c, address(this), phi); // hook rút phần của mình; số dư tạm của hook thành -phi
        return (IHooks.afterSwap.selector, int128(uint128(phi))); // +phi: PoolManager ghi có cho hook, ghi nợ người đổi
    }
}

/// Hook 4: lệnh giới hạn bán currency0. Người đặt gửi currency0 vào một khoảng rộng đúng một khoảng
/// cách tick, nằm trên giá hiện tại. Khi một lệnh đổi đưa tick qua hết khoảng, vị thế đã chuyển hết
/// sang currency1; afterSwap rút vị thế và giữ currency1 dưới dạng số dư ERC-6909 cho người đặt.
/// Bản rút gọn: afterSwap duyệt mọi lệnh đang mở, nên chi phí tăng theo số lệnh.
contract HookLenhGioiHan is HookCoSo, IUnlockCallback {
    using StateLibrary for IPoolManager;

    struct Lenh {
        address chu;
        PoolKey khoa;
        int24 tickDuoi;
        uint128 thanhKhoan;
        bool daKhop;
        bool daRut;
        uint256 nhan1; // currency1 thu được khi khớp, gồm cả phí của vị thế
    }

    Lenh[] public cacLenh;

    event DatLenh(uint256 id, address chu, int24 tickDuoi, uint256 gui0);
    event KhopLenh(uint256 id, uint256 nhan1);

    error KhongPhaiChu();
    error TickKhongHopLe();
    error DaRut();

    constructor(IPoolManager _pm) HookCoSo(_pm) {}

    function quyen() public pure override returns (Hooks.Permissions memory q) {
        q.afterSwap = true;
    }

    /// Đặt lệnh bán: nạp `thanhKhoan` vào khoảng [tickDuoi, tickDuoi + khoảng cách tick). Người đặt phải
    /// approve currency0 cho hook trước.
    function dat(PoolKey calldata khoa, int24 tickDuoi, uint128 thanhKhoan) external returns (uint256 id) {
        (, int24 tick,,) = pm.getSlot0(khoa.toId());
        if (tickDuoi <= tick) revert TickKhongHopLe();
        id = cacLenh.length;
        cacLenh.push(Lenh(msg.sender, khoa, tickDuoi, thanhKhoan, false, false, 0));
        pm.unlock(abi.encode(uint8(0), id));
    }

    /// Rút: lệnh đã khớp trả currency1; lệnh chưa khớp bị hủy và trả lại những gì vị thế đang có.
    function rut(uint256 id) external {
        Lenh storage l = cacLenh[id];
        if (msg.sender != l.chu) revert KhongPhaiChu();
        if (l.daRut) revert DaRut();
        l.daRut = true;
        pm.unlock(abi.encode(uint8(1), id));
    }

    function unlockCallback(bytes calldata data) external chiPoolManager returns (bytes memory) {
        (uint8 viec, uint256 id) = abi.decode(data, (uint8, uint256));
        Lenh storage l = cacLenh[id];
        PoolKey memory k = l.khoa;
        if (viec == 0) {
            (BalanceDelta d,) = pm.modifyLiquidity(k, _thamSo(l, id, int256(uint256(l.thanhKhoan))), "");
            uint256 gui0 = uint256(uint128(-d.amount0()));
            pm.sync(k.currency0);
            IToken(Currency.unwrap(k.currency0)).transferFrom(l.chu, address(pm), gui0);
            pm.settle();
            emit DatLenh(id, l.chu, l.tickDuoi, gui0);
        } else if (l.daKhop) {
            pm.burn(address(this), uint256(uint160(Currency.unwrap(k.currency1))), l.nhan1);
            pm.take(k.currency1, l.chu, l.nhan1);
        } else {
            (BalanceDelta d,) = pm.modifyLiquidity(k, _thamSo(l, id, -int256(uint256(l.thanhKhoan))), "");
            if (d.amount0() > 0) pm.take(k.currency0, l.chu, uint256(uint128(d.amount0())));
            if (d.amount1() > 0) pm.take(k.currency1, l.chu, uint256(uint128(d.amount1())));
        }
        return "";
    }

    function _thamSo(Lenh storage l, uint256 id, int256 dL) internal view returns (IPoolManager.ModifyLiquidityParams memory) {
        return IPoolManager.ModifyLiquidityParams(l.tickDuoi, l.tickDuoi + l.khoa.tickSpacing, dL, bytes32(id));
    }

    function afterSwap(address, PoolKey calldata key, IPoolManager.SwapParams calldata, BalanceDelta, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4, int128)
    {
        PoolId pid = key.toId();
        (, int24 tick,,) = pm.getSlot0(pid);
        for (uint256 id = 0; id < cacLenh.length; id++) {
            Lenh storage l = cacLenh[id];
            if (l.daKhop || l.daRut) continue;
            if (PoolId.unwrap(l.khoa.toId()) != PoolId.unwrap(pid)) continue;
            if (tick < l.tickDuoi + key.tickSpacing) continue; // giá chưa qua hết khoảng
            (BalanceDelta d,) = pm.modifyLiquidity(key, _thamSo(l, id, -int256(uint256(l.thanhKhoan))), "");
            uint256 nhan1 = uint256(uint128(d.amount1()));
            pm.mint(address(this), uint256(uint160(Currency.unwrap(key.currency1))), nhan1);
            l.daKhop = true;
            l.nhan1 = nhan1;
            emit KhopLenh(id, nhan1);
        }
        return (IHooks.afterSwap.selector, 0);
    }
}

/// Hook 5: hook hỏng, để quan sát cách PoolManager xử lý. Chế độ 1: từ chối; chế độ 2: trả về sai
/// bộ chọn hàm.
contract HookHong is HookCoSo {
    uint8 public cheDo;

    error TuChoi(uint256 ma);

    constructor(IPoolManager _pm) HookCoSo(_pm) {}

    function quyen() public pure override returns (Hooks.Permissions memory q) {
        q.beforeSwap = true;
        q.beforeRemoveLiquidity = true;
    }

    function datCheDo(uint8 c) external {
        cheDo = c;
    }

    function beforeSwap(address, PoolKey calldata, IPoolManager.SwapParams calldata, bytes calldata)
        external
        view
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        if (cheDo == 1) revert TuChoi(42);
        bytes4 chon = cheDo == 2 ? IHooks.afterSwap.selector : IHooks.beforeSwap.selector;
        return (chon, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    function beforeRemoveLiquidity(address, PoolKey calldata, IPoolManager.ModifyLiquidityParams calldata, bytes calldata)
        external
        view
        override
        returns (bytes4)
    {
        if (cheDo == 1) revert TuChoi(7);
        return IHooks.beforeRemoveLiquidity.selector;
    }
}

/// Hook 6: tỉ giá cố định 1 đổi 1, thay cho đường cong của lõi. Ở beforeSwap, hook nhận toàn bộ lượng
/// được nêu và tự cấp lượng bằng đúng như vậy của loại tiền kia, nên pool của lõi không đổi gì.
/// Hook giữ kho của mình dưới dạng số dư ERC-6909 trong PoolManager.
contract HookTiGiaCoDinh is HookCoSo, IUnlockCallback {
    constructor(IPoolManager _pm) HookCoSo(_pm) {}

    function quyen() public pure override returns (Hooks.Permissions memory q) {
        q.beforeSwap = true;
        q.beforeSwapReturnDelta = true;
    }

    /// Nạp kho cho hook: người gọi phải approve token cho hook trước.
    function nap(Currency c, uint256 luong) external {
        pm.unlock(abi.encode(msg.sender, c, luong));
    }

    function unlockCallback(bytes calldata data) external chiPoolManager returns (bytes memory) {
        (address nguon, Currency c, uint256 luong) = abi.decode(data, (address, Currency, uint256));
        pm.sync(c);
        IToken(Currency.unwrap(c)).transferFrom(nguon, address(pm), luong);
        pm.settle();
        pm.mint(address(this), uint256(uint160(Currency.unwrap(c))), luong);
        return "";
    }

    function beforeSwap(address, PoolKey calldata key, IPoolManager.SwapParams calldata p, bytes calldata)
        external
        override
        chiPoolManager
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        bool vaoChoTruoc = p.amountSpecified < 0;
        uint256 luong = vaoChoTruoc ? uint256(-p.amountSpecified) : uint256(p.amountSpecified);
        // loại tiền vào và loại tiền ra của lệnh đổi
        (Currency vao, Currency ra) = p.zeroForOne ? (key.currency0, key.currency1) : (key.currency1, key.currency0);
        pm.mint(address(this), uint256(uint160(Currency.unwrap(vao))), luong); // hook nhận lượng vào
        pm.burn(address(this), uint256(uint160(Currency.unwrap(ra))), luong); // hook cấp lượng ra từ kho
        int128 x = int128(uint128(luong));
        // (phần được nêu lượng; phần không được nêu lượng), dương là hook nhận
        BeforeSwapDelta d = vaoChoTruoc ? toBeforeSwapDelta(x, -x) : toBeforeSwapDelta(-x, x);
        return (IHooks.beforeSwap.selector, d, 0);
    }
}

/// Hook 7: phí rút 1%. Ở afterRemoveLiquidity, hook lấy một phần trăm của mọi lượng dương mà người
/// gọi sắp nhận, gồm cả phần gốc và phí của vị thế.
contract HookPhiRut is HookCoSo {
    constructor(IPoolManager _pm) HookCoSo(_pm) {}

    function quyen() public pure override returns (Hooks.Permissions memory q) {
        q.afterRemoveLiquidity = true;
        q.afterRemoveLiquidityReturnDelta = true;
    }

    function afterRemoveLiquidity(
        address,
        PoolKey calldata key,
        IPoolManager.ModifyLiquidityParams calldata,
        BalanceDelta d,
        BalanceDelta,
        bytes calldata
    ) external override chiPoolManager returns (bytes4, BalanceDelta) {
        int128 p0 = d.amount0() > 0 ? d.amount0() / 100 : int128(0);
        int128 p1 = d.amount1() > 0 ? d.amount1() / 100 : int128(0);
        if (p0 > 0) pm.take(key.currency0, address(this), uint256(uint128(p0)));
        if (p1 > 0) pm.take(key.currency1, address(this), uint256(uint128(p1)));
        return (IHooks.afterRemoveLiquidity.selector, toBalanceDelta(p0, p1));
    }
}
