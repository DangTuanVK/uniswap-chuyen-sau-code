// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {IHooks} from "v4-core/interfaces/IHooks.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {IPositionManager} from "v4-periphery/interfaces/IPositionManager.sol";
import {IV4Router} from "v4-periphery/interfaces/IV4Router.sol";
import {Actions} from "v4-periphery/libraries/Actions.sol";
import {IAllowanceTransfer} from "permit2/src/interfaces/IAllowanceTransfer.sol";
import {ISignatureTransfer} from "permit2/src/interfaces/ISignatureTransfer.sol";
import {IUniswapV2Factory} from "v2-core/interfaces/IUniswapV2Factory.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {IUniswapV3Factory} from "v3-core/interfaces/IUniswapV3Factory.sol";
import {IUniswapV3Pool} from "v3-core/interfaces/IUniswapV3Pool.sol";
import {INonfungiblePositionManager} from "@uniswap/v3-periphery/contracts/interfaces/INonfungiblePositionManager.sol";
import {Commands} from "universal-router/libraries/Commands.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

interface IRouter {
    function execute(bytes calldata commands, bytes[] calldata inputs, uint256 deadline) external payable;
    function execute(bytes calldata commands, bytes[] calldata inputs) external payable;
}

interface IPermit2Day is IAllowanceTransfer, ISignatureTransfer {}

interface IERC721Toi {
    function ownerOf(uint256 id) external view returns (address);
}

// Ví dụ của chương 10: Permit2 (bản đã triển khai) và UniversalRouter thật, trên một pool v2 (A/B), một
// pool v3 (B/C), hai pool v4 (C/D và B/C). Mọi chữ ký do khóa thử ký bằng vm.sign; mã băm EIP-712 được
// tính tay trong tệp này và tính lại bằng Python ở doi_chieu.py.
// Chạy: ./tao-remapping.sh && forge test --match-path 'ch10/UniversalRouter.t.sol' -vv
contract UniversalRouterTest is Test {
    uint256 constant E18 = 1e18;
    uint160 constant Q96 = 2 ** 96;
    uint256 constant KHOA_ALICE = 0xA11CE;
    uint256 constant KHOA_MALLORY = 0xBAD;
    address constant DIA_CHI_NGUOI_GOI = address(1); // ActionConstants.MSG_SENDER
    address constant DIA_CHI_ROUTER = address(2); // ActionConstants.ADDRESS_THIS
    uint256 constant SO_DU_HOP_DONG = 1 << 255; // ActionConstants.CONTRACT_BALANCE

    bytes32 constant DOMAIN_TYPEHASH = keccak256("EIP712Domain(string name,uint256 chainId,address verifyingContract)");
    bytes32 constant PERMIT_DETAILS_TYPEHASH = keccak256("PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)");
    bytes32 constant PERMIT_SINGLE_TYPEHASH = keccak256(
        "PermitSingle(PermitDetails details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)"
    );
    bytes32 constant TOKEN_PERMISSIONS_TYPEHASH = keccak256("TokenPermissions(address token,uint256 amount)");
    bytes32 constant PERMIT_TRANSFER_FROM_TYPEHASH = keccak256(
        "PermitTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)"
    );
    // nhân chứng của ví dụ: một lệnh có mã số
    string constant KIEU_NHAN_CHUNG = "Lenh witness)Lenh(uint256 ma)TokenPermissions(address token,uint256 amount)";
    bytes32 constant LENH_TYPEHASH = keccak256("Lenh(uint256 ma)");

    IPermit2Day permit2;
    IRouter ur;
    IPoolManager pm;
    IPositionManager posm;
    IUniswapV2Factory nhaMayV2;
    IUniswapV2Pair capV2;
    IUniswapV3Factory nhaMayV3;
    IUniswapV3Pool poolV3;
    INonfungiblePositionManager npm;
    address weth;
    TokenThu tA;
    TokenThu tB;
    TokenThu tC;
    TokenThu tD;
    PoolKey keyCD;
    PoolKey keyBC;
    address alice;
    address mallory;
    address bob = address(0xB0B);
    address carol = address(0xCA401);
    address dave = address(0xDA7E);
    address erin = address(0xE414);

    function setUp() public {
        vm.warp(1_800_000_000);
        alice = vm.addr(KHOA_ALICE);
        mallory = vm.addr(KHOA_MALLORY);
        tA = new TokenThu("A", "A");
        tB = new TokenThu("B", "B");
        tC = new TokenThu("C", "C");
        tD = new TokenThu("D", "D");
        permit2 = IPermit2Day(deployCode("Permit2.sol:Permit2"));
        weth = deployCode("WETH.sol:WETH");
        pm = IPoolManager(deployCode("PoolManager.sol:PoolManager", abi.encode(address(this))));
        posm = IPositionManager(
            deployCode("PositionManager.sol:PositionManager", abi.encode(address(pm), address(permit2), uint256(300_000), address(0), weth))
        );
        bytes32 bamCap = _dungV2();
        nhaMayV3 = IUniswapV3Factory(deployCode("UniswapV3Factory.sol:UniswapV3Factory"));
        npm = INonfungiblePositionManager(
            deployCode("NonfungiblePositionManager.sol:NonfungiblePositionManager", abi.encode(address(nhaMayV3), weth, address(0)))
        );
        bytes32 bamPool = keccak256(vm.getCode("UniswapV3Pool.sol:UniswapV3Pool"));
        ur = IRouter(
            deployCode(
                "UniversalRouter.sol:UniversalRouter",
                abi.encode(address(permit2), weth, address(nhaMayV2), address(nhaMayV3), bamCap, bamPool, address(pm), address(npm), address(posm))
            )
        );
        _nhan();
        _dungPool();
        address[5] memory ds = [alice, bob, carol, dave, mallory];
        for (uint256 i = 0; i < 5; i++) {
            tA.duc(ds[i], 1000 * E18);
            tB.duc(ds[i], 1000 * E18);
            tC.duc(ds[i], 1000 * E18);
        }
        // Alice cấp quyền một lần cho Permit2 trên từng token; mọi quyền về sau đi qua Permit2
        vm.startPrank(alice);
        tA.approve(address(permit2), type(uint256).max);
        tB.approve(address(permit2), type(uint256).max);
        tC.approve(address(permit2), type(uint256).max);
        vm.stopPrank();
    }

    function _nhan() internal {
        vm.label(address(tA), "TokenA");
        vm.label(address(tB), "TokenB");
        vm.label(address(tC), "TokenC");
        vm.label(address(tD), "TokenD");
        vm.label(address(permit2), "Permit2");
        vm.label(address(ur), "UniversalRouter");
        vm.label(address(pm), "PoolManager");
        vm.label(address(posm), "PositionManager");
        vm.label(address(npm), "NPMv3");
        vm.label(alice, "Alice");
        vm.label(erin, "Erin");
    }

    // nhà máy v2 từ bản dựng chính thức (xem thuvien/v2/DungV2.sol); trả về mã băm init code của pool
    function _dungV2() internal returns (bytes32 bamCap) {
        string memory json = vm.readFile("thuvien/v2/ban-dung/UniswapV2Factory.json");
        bytes memory ma = abi.encodePacked(vm.parseBytes(string.concat("0x", vm.parseJsonString(json, ".evm.bytecode.object"))), abi.encode(address(0)));
        address a;
        assembly {
            a := create(0, add(ma, 0x20), mload(ma))
        }
        nhaMayV2 = IUniswapV2Factory(a);
        json = vm.readFile("thuvien/v2/ban-dung/UniswapV2Pair.json");
        bamCap = keccak256(vm.parseBytes(string.concat("0x", vm.parseJsonString(json, ".evm.bytecode.object"))));
    }

    function _khoa(TokenThu x, TokenThu y) internal pure returns (PoolKey memory) {
        (address a, address b) = address(x) < address(y) ? (address(x), address(y)) : (address(y), address(x));
        return PoolKey(Currency.wrap(a), Currency.wrap(b), 3000, 60, IHooks(address(0)));
    }

    function _dungPool() internal {
        tA.duc(address(this), 1_000_000 * E18);
        tB.duc(address(this), 1_000_000 * E18);
        tC.duc(address(this), 1_000_000 * E18);
        tD.duc(address(this), 1_000_000 * E18);
        // v2: 1000 A và 2000 B
        capV2 = IUniswapV2Pair(nhaMayV2.createPair(address(tA), address(tB)));
        tA.transfer(address(capV2), 1000 * E18);
        tB.transfer(address(capV2), 2000 * E18);
        capV2.mint(address(this));
        // v3: B/C, phí 0,3%, giá 1, L = 100000 trên [-6000, 6000)
        poolV3 = IUniswapV3Pool(nhaMayV3.createPool(address(tB), address(tC), 3000));
        poolV3.initialize(Q96);
        poolV3.mint(address(this), -6000, 6000, uint128(100_000 * E18), "");
        // v4: C/D và B/C, cùng tham số
        keyCD = _khoa(tC, tD);
        keyBC = _khoa(tB, tC);
        pm.initialize(keyCD, Q96);
        pm.initialize(keyBC, Q96);
        TokenThu[3] memory ts = [tB, tC, tD];
        for (uint256 i = 0; i < 3; i++) {
            ts[i].approve(address(permit2), type(uint256).max);
            permit2.approve(address(ts[i]), address(posm), type(uint160).max, type(uint48).max);
        }
        _mintV4(keyCD, 100_000 * E18);
        _mintV4(keyBC, 100_000 * E18);
        vm.label(address(capV2), "PairV2");
        vm.label(address(poolV3), "PoolV3");
    }

    function uniswapV3MintCallback(uint256 a0, uint256 a1, bytes calldata) external {
        TokenThu(IUniswapV3Pool(msg.sender).token0()).transfer(msg.sender, a0);
        TokenThu(IUniswapV3Pool(msg.sender).token1()).transfer(msg.sender, a1);
    }

    function _mintV4(PoolKey memory k, uint256 L) internal {
        bytes[] memory ts = new bytes[](2);
        ts[0] = abi.encode(k, int24(-6000), int24(6000), L, type(uint128).max, type(uint128).max, address(this), bytes(""));
        ts[1] = abi.encode(k.currency0, k.currency1);
        posm.modifyLiquidities(abi.encode(abi.encodePacked(uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR)), ts), block.timestamp);
    }

    // ---------------------------------------------------------------- EIP-712 tính tay

    function _domain() internal view returns (bytes32) {
        return keccak256(abi.encode(DOMAIN_TYPEHASH, keccak256("Permit2"), block.chainid, address(permit2)));
    }

    function _digest(bytes32 bamCauTruc) internal view returns (bytes32) {
        return keccak256(abi.encodePacked("\x19\x01", _domain(), bamCauTruc));
    }

    function _bamPermitSingle(IAllowanceTransfer.PermitSingle memory p) internal pure returns (bytes32) {
        bytes32 bamChiTiet =
            keccak256(abi.encode(PERMIT_DETAILS_TYPEHASH, p.details.token, p.details.amount, p.details.expiration, p.details.nonce));
        return keccak256(abi.encode(PERMIT_SINGLE_TYPEHASH, bamChiTiet, p.spender, p.sigDeadline));
    }

    function _ky(uint256 khoa, bytes32 digest) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(khoa, digest);
        return abi.encodePacked(r, s, v);
    }

    // dạng gọn 64 byte của ERC-2098: bit cao nhất của s mang yParity
    function _kyGon(uint256 khoa, bytes32 digest) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(khoa, digest);
        return abi.encodePacked(r, bytes32(uint256(s) | (uint256(v - 27) << 255)));
    }

    function _permit(address token, uint160 luong, uint48 soThuTu, address nguoiTieu) internal view returns (IAllowanceTransfer.PermitSingle memory) {
        return IAllowanceTransfer.PermitSingle(
            IAllowanceTransfer.PermitDetails(token, luong, uint48(block.timestamp + 30 days), soThuTu), nguoiTieu, block.timestamp + 1 hours
        );
    }

    function _inHanMuc(string memory nhan, address token, address nguoiTieu) internal view {
        (uint160 luong, uint48 han, uint48 soThuTu) = permit2.allowance(alice, token, nguoiTieu);
        console.log(string.concat(nhan, " luong ", vm.toString(uint256(luong)), " han ", vm.toString(uint256(han)), " nonce ", vm.toString(uint256(soThuTu))));
    }

    // ---------------------------------------------------------------- 1. chữ ký cấp hạn mức

    function test_ChuKy() public {
        IAllowanceTransfer.PermitSingle memory p = _permit(address(tA), uint160(500 * E18), 0, bob);
        bytes32 bam = _bamPermitSingle(p);
        bytes32 digest = _digest(bam);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(KHOA_ALICE, digest);
        console.log("CHU_KY");
        console.log("chainid", block.chainid);
        console.log("permit2", address(permit2));
        console.log("alice", alice);
        console.log("token", address(tA));
        console.log("spender", bob);
        console.log("amount", uint256(p.details.amount));
        console.log("expiration", uint256(p.details.expiration));
        console.log("nonce", uint256(p.details.nonce));
        console.log("sigDeadline", p.sigDeadline);
        console.log("domain_typehash", vm.toString(DOMAIN_TYPEHASH));
        console.log("details_typehash", vm.toString(PERMIT_DETAILS_TYPEHASH));
        console.log("single_typehash", vm.toString(PERMIT_SINGLE_TYPEHASH));
        console.log("domain_separator", vm.toString(_domain()));
        console.log("domain_separator_khop_hop_dong", _domain() == permit2.DOMAIN_SEPARATOR());
        console.log("struct_hash", vm.toString(bam));
        console.log("digest", vm.toString(digest));
        console.log("v", uint256(v));
        console.log("r", vm.toString(r));
        console.log("s", vm.toString(s));
        // ai cũng nộp được chữ ký: ở đây Carol nộp
        vm.prank(carol);
        permit2.permit(alice, p, abi.encodePacked(r, s, v));
        _inHanMuc("sau_permit", address(tA), bob);
        // nộp lại cùng chữ ký
        vm.expectRevert(bytes4(keccak256("InvalidNonce()")));
        permit2.permit(alice, p, abi.encodePacked(r, s, v));
        console.log("nop_lai InvalidNonce");
        _chuKySai();
    }

    function _chuKySai() internal {
        // nonce đúng (1) nhưng người khác ký
        IAllowanceTransfer.PermitSingle memory p = _permit(address(tA), uint160(900 * E18), 1, bob);
        bytes memory ck = _ky(KHOA_MALLORY, _digest(_bamPermitSingle(p)));
        vm.expectRevert(bytes4(keccak256("InvalidSigner()")));
        permit2.permit(alice, p, ck);
        console.log("nguoi_khac_ky InvalidSigner");
        // Alice ký, nhưng người nộp sửa lượng
        ck = _ky(KHOA_ALICE, _digest(_bamPermitSingle(p)));
        p.details.amount = uint160(901 * E18);
        vm.expectRevert(bytes4(keccak256("InvalidSigner()")));
        permit2.permit(alice, p, ck);
        console.log("sua_luong InvalidSigner");
        p.details.amount = uint160(900 * E18);
        // quá hạn nộp chữ ký
        uint256 t = block.timestamp;
        vm.warp(p.sigDeadline + 1);
        vm.expectRevert(abi.encodeWithSignature("SignatureExpired(uint256)", p.sigDeadline));
        permit2.permit(alice, p, ck);
        console.log("qua_han_nop SignatureExpired");
        vm.warp(t);
        // chữ ký dạng gọn 64 byte
        bytes memory gon = _kyGon(KHOA_ALICE, _digest(_bamPermitSingle(p)));
        console.log("do_dai_chu_ky_gon", gon.length);
        permit2.permit(alice, p, gon);
        _inHanMuc("sau_permit_gon", address(tA), bob);
    }

    // ---------------------------------------------------------------- 2. hạn mức: tiêu, hết hạn, thu hồi

    function test_HanMuc() public {
        console.log("HAN_MUC");
        IAllowanceTransfer.PermitSingle memory p = _permit(address(tA), uint160(500 * E18), 0, bob);
        permit2.permit(alice, p, _ky(KHOA_ALICE, _digest(_bamPermitSingle(p))));
        vm.prank(bob);
        permit2.transferFrom(alice, carol, uint160(200 * E18), address(tA));
        _inHanMuc("sau_khi_tieu_200", address(tA), bob);
        console.log("carol_nhan", tA.balanceOf(carol) - 1000 * E18);
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("InsufficientAllowance(uint256)", 300 * E18));
        permit2.transferFrom(alice, carol, uint160(301 * E18), address(tA));
        console.log("tieu_301 InsufficientAllowance(300)");
        // người khác không dùng được hạn mức của Bob
        vm.prank(dave);
        vm.expectRevert(abi.encodeWithSignature("AllowanceExpired(uint256)", 0));
        permit2.transferFrom(alice, dave, uint160(1), address(tA));
        console.log("dave_tieu AllowanceExpired(0)");
        // hết hạn
        uint256 t = block.timestamp;
        vm.warp(uint256(p.details.expiration) + 1);
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("AllowanceExpired(uint256)", uint256(p.details.expiration)));
        permit2.transferFrom(alice, carol, uint160(1), address(tA));
        console.log("sau_30_ngay AllowanceExpired");
        vm.warp(t);
        _hanMucDacBiet();
    }

    function _hanMucDacBiet() internal {
        // hạn mức tối đa không bị trừ
        vm.prank(alice);
        permit2.approve(address(tB), bob, type(uint160).max, uint48(block.timestamp + 1 days));
        vm.prank(bob);
        permit2.transferFrom(alice, carol, uint160(5 * E18), address(tB));
        (uint160 luong,,) = permit2.allowance(alice, address(tB), bob);
        console.log("han_muc_toi_da_khong_bi_tru", luong == type(uint160).max);
        // expiration = 0: chỉ có hiệu lực trong khối hiện tại
        vm.prank(alice);
        permit2.approve(address(tC), bob, uint160(E18), 0);
        (, uint48 han,) = permit2.allowance(alice, address(tC), bob);
        console.log("expiration_0_luu_thanh_thoi_gian_khoi", uint256(han) == block.timestamp);
        vm.warp(block.timestamp + 1);
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("AllowanceExpired(uint256)", uint256(han)));
        permit2.transferFrom(alice, carol, uint160(1), address(tC));
        console.log("khoi_sau AllowanceExpired");
        // lockdown: thu hồi nhiều hạn mức trong một giao dịch
        IAllowanceTransfer.TokenSpenderPair[] memory cap = new IAllowanceTransfer.TokenSpenderPair[](2);
        cap[0] = IAllowanceTransfer.TokenSpenderPair(address(tA), bob);
        cap[1] = IAllowanceTransfer.TokenSpenderPair(address(tB), bob);
        vm.prank(alice);
        permit2.lockdown(cap);
        _inHanMuc("sau_lockdown_A", address(tA), bob);
        // vô hiệu các chữ ký đã phát: nâng nonce
        vm.prank(alice);
        vm.expectRevert(bytes4(keccak256("ExcessiveInvalidation()")));
        permit2.invalidateNonces(address(tA), bob, 70000);
        console.log("nang_nonce_70000 ExcessiveInvalidation");
        vm.prank(alice);
        permit2.invalidateNonces(address(tA), bob, 11);
        _inHanMuc("sau_invalidateNonces_11", address(tA), bob);
    }

    // ---------------------------------------------------------------- 3. chuyển theo chữ ký

    function _bamChuyen(address token, uint256 luong, address nguoiTieu, uint256 soNgauNhien, uint256 han) internal pure returns (bytes32) {
        bytes32 bamQuyen = keccak256(abi.encode(TOKEN_PERMISSIONS_TYPEHASH, token, luong));
        return keccak256(abi.encode(PERMIT_TRANSFER_FROM_TYPEHASH, bamQuyen, nguoiTieu, soNgauNhien, han));
    }

    function _chuyen(address nguoiGoi, uint256 soNgauNhien, uint256 yeuCau) internal {
        uint256 han = block.timestamp + 1 hours;
        ISignatureTransfer.PermitTransferFrom memory p =
            ISignatureTransfer.PermitTransferFrom(ISignatureTransfer.TokenPermissions(address(tA), 100 * E18), soNgauNhien, han);
        // chữ ký gắn với Bob: trường spender của cấu trúc được ký là msg.sender của lời gọi
        bytes memory ck = _ky(KHOA_ALICE, _digest(_bamChuyen(address(tA), 100 * E18, bob, soNgauNhien, han)));
        vm.prank(nguoiGoi);
        permit2.permitTransferFrom(p, ISignatureTransfer.SignatureTransferDetails(carol, yeuCau), alice, ck);
    }

    function test_ChuyenTheoChuKy() public {
        console.log("CHUYEN_THEO_CHU_KY");
        console.log("transfer_typehash", vm.toString(PERMIT_TRANSFER_FROM_TYPEHASH));
        _chuyen(bob, 5, 60 * E18);
        console.log("carol_nhan", tA.balanceOf(carol) - 1000 * E18);
        console.log("bitmap_tu_0_sau_nonce_5", permit2.nonceBitmap(alice, 0));
        vm.expectRevert(bytes4(keccak256("InvalidNonce()")));
        this.goiChuyen(bob, 5, 60 * E18);
        console.log("dung_lai_nonce_5 InvalidNonce");
        _chuyen(bob, 3, 10 * E18); // số nhỏ hơn, dùng sau: không cần thứ tự
        console.log("bitmap_tu_0_sau_nonce_3", permit2.nonceBitmap(alice, 0));
        _chuyen(bob, 263, 10 * E18); // 263 = 1 * 256 + 7
        console.log("bitmap_tu_1_sau_nonce_263", permit2.nonceBitmap(alice, 1));
        vm.expectRevert(abi.encodeWithSignature("InvalidAmount(uint256)", 100 * E18));
        this.goiChuyen(bob, 8, 101 * E18);
        console.log("yeu_cau_101 InvalidAmount(100)");
        vm.expectRevert(bytes4(keccak256("InvalidSigner()")));
        this.goiChuyen(dave, 8, 10 * E18);
        console.log("dave_dung_chu_ky_cap_cho_bob InvalidSigner");
        vm.prank(alice);
        permit2.invalidateUnorderedNonces(0, 1 << 9);
        vm.expectRevert(bytes4(keccak256("InvalidNonce()")));
        this.goiChuyen(bob, 9, 10 * E18);
        console.log("nonce_9_da_bi_huy InvalidNonce");
        console.log("bitmap_tu_0_cuoi", permit2.nonceBitmap(alice, 0));
        (uint160 luong,,) = permit2.allowance(alice, address(tA), bob);
        console.log("han_muc_luu_tru_cua_bob", uint256(luong));
        _nhanChung();
    }

    function goiChuyen(address nguoiGoi, uint256 soNgauNhien, uint256 yeuCau) external {
        _chuyen(nguoiGoi, soNgauNhien, yeuCau);
    }

    // chữ ký kèm nhân chứng: Alice ký cả lệnh mã 42; người tiêu không đổi được mã
    function _nhanChung() internal {
        uint256 han = block.timestamp + 1 hours;
        bytes32 kieu = keccak256(
            abi.encodePacked("PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline,", KIEU_NHAN_CHUNG)
        );
        bytes32 nhanChung = keccak256(abi.encode(LENH_TYPEHASH, uint256(42)));
        bytes32 bam =
            keccak256(abi.encode(kieu, keccak256(abi.encode(TOKEN_PERMISSIONS_TYPEHASH, address(tA), 100 * E18)), bob, uint256(20), han, nhanChung));
        bytes memory ck = _ky(KHOA_ALICE, _digest(bam));
        ISignatureTransfer.PermitTransferFrom memory p =
            ISignatureTransfer.PermitTransferFrom(ISignatureTransfer.TokenPermissions(address(tA), 100 * E18), 20, han);
        ISignatureTransfer.SignatureTransferDetails memory ct = ISignatureTransfer.SignatureTransferDetails(carol, 7 * E18);
        console.log("witness_typehash", vm.toString(kieu));
        console.log("witness", vm.toString(nhanChung));
        bytes32 sai = keccak256(abi.encode(LENH_TYPEHASH, uint256(43)));
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("InvalidSigner()")));
        permit2.permitWitnessTransferFrom(p, ct, alice, sai, KIEU_NHAN_CHUNG, ck);
        console.log("doi_ma_lenh_thanh_43 InvalidSigner");
        uint256 c0 = tA.balanceOf(carol);
        vm.prank(bob);
        permit2.permitWitnessTransferFrom(p, ct, alice, nhanChung, KIEU_NHAN_CHUNG, ck);
        console.log("lenh_42_carol_nhan", tA.balanceOf(carol) - c0);
    }

    // ---------------------------------------------------------------- 4. một giao dịch qua v2, v3, v4

    function _lenhV4(uint256 raToiThieu) internal view returns (bytes memory) {
        bool cTruocD = address(tC) < address(tD);
        bytes memory hd = abi.encodePacked(uint8(Actions.SETTLE), uint8(Actions.SWAP_EXACT_IN_SINGLE), uint8(Actions.TAKE_ALL));
        bytes[] memory ts = new bytes[](3);
        ts[0] = abi.encode(address(tC), SO_DU_HOP_DONG, false); // router trả bằng toàn bộ C đang giữ
        ts[1] = abi.encode(IV4Router.ExactInputSingleParams(keyCD, cTruocD, 0, 0, bytes(""))); // amountIn = OPEN_DELTA
        ts[2] = abi.encode(address(tD), raToiThieu);
        return abi.encode(hd, ts);
    }

    function _baChang(uint256 vao, uint256 raToiThieu) internal view returns (bytes memory lenh, bytes[] memory dv) {
        IAllowanceTransfer.PermitSingle memory p = _permit(address(tA), uint160(vao), 0, address(ur));
        bytes memory ck = _ky(KHOA_ALICE, _digest(_bamPermitSingle(p)));
        address[] memory duongV2 = new address[](2);
        duongV2[0] = address(tA);
        duongV2[1] = address(tB);
        lenh = abi.encodePacked(
            uint8(Commands.PERMIT2_PERMIT), uint8(Commands.V2_SWAP_EXACT_IN), uint8(Commands.V3_SWAP_EXACT_IN), uint8(Commands.V4_SWAP)
        );
        dv = new bytes[](4);
        dv[0] = abi.encode(p, ck);
        dv[1] = abi.encode(DIA_CHI_ROUTER, vao, uint256(0), duongV2, true);
        dv[2] = abi.encode(DIA_CHI_ROUTER, SO_DU_HOP_DONG, uint256(0), abi.encodePacked(address(tB), uint24(3000), address(tC)), false);
        dv[3] = _lenhV4(raToiThieu);
    }

    function test_BaChang() public {
        (bytes memory lenh, bytes[] memory dv) = _baChang(10 * E18, 0);
        console.log("BA_CHANG");
        console.log("commands", vm.toString(lenh));
        console.log("do_dai_input", dv[0].length, dv[1].length, dv[2].length);
        console.log("do_dai_input_v4", dv[3].length);
        uint256 a0 = tA.balanceOf(alice);
        vm.recordLogs();
        vm.prank(alice);
        ur.execute(lenh, dv, block.timestamp);
        Vm.Log[] memory nk = vm.getRecordedLogs();
        bytes32 chuKy = keccak256("Transfer(address,address,uint256)");
        for (uint256 i = 0; i < nk.length; i++) {
            if (nk[i].topics[0] != chuKy || nk[i].topics.length != 3) continue;
            if (address(uint160(uint256(nk[i].topics[2]))) != address(ur)) continue;
            if (nk[i].emitter == address(tB)) console.log("router_nhan_B", abi.decode(nk[i].data, (uint256)));
            if (nk[i].emitter == address(tC)) console.log("router_nhan_C", abi.decode(nk[i].data, (uint256)));
        }
        console.log("alice_tra_A", a0 - tA.balanceOf(alice));
        console.log("alice_nhan_D", tD.balanceOf(alice));
        console.log("router_con_B", tB.balanceOf(address(ur)));
        console.log("router_con_C", tC.balanceOf(address(ur)));
        console.log("router_con_D", tD.balanceOf(address(ur)));
        _inHanMuc("han_muc_cua_router", address(tA), address(ur));
        (uint256 r0, uint256 r1,) = capV2.getReserves();
        console.log("v2_du_tru_A", address(tA) < address(tB) ? r0 : r1);
        console.log("v2_du_tru_B", address(tA) < address(tB) ? r1 : r0);
        console.log("B_truoc_C", address(tB) < address(tC));
        console.log("C_truoc_D", address(tC) < address(tD));
        // lượng nhận tối thiểu cao hơn kết quả: cả giao dịch bị hủy, kể cả lệnh permit
        (lenh, dv) = _baChang(10 * E18, 20 * E18);
        dv[0] = abi.encode(_permit(address(tA), uint160(10 * E18), 1, address(ur)), _ky(KHOA_ALICE, _digest(_bamPermitSingle(_permit(address(tA), uint160(10 * E18), 1, address(ur))))));
        vm.prank(alice);
        try ur.execute(lenh, dv, block.timestamp) {
            console.log("khong_bi_huy");
        } catch (bytes memory loi) {
            console.log("toi_thieu_20_D_loi_la_V4TooLittleReceived", bytes4(loi) == bytes4(keccak256("V4TooLittleReceived(uint256,uint256)")));
        }
        _inHanMuc("sau_giao_dich_bi_huy", address(tA), address(ur));
    }

    // ---------------------------------------------------------------- 5. lệnh lỗi và cờ cho phép lỗi

    function _capQuyenTrucTiep() internal {
        vm.startPrank(alice);
        permit2.approve(address(tA), address(ur), type(uint160).max, type(uint48).max);
        permit2.approve(address(tB), address(ur), type(uint160).max, type(uint48).max);
        vm.stopPrank();
    }

    function _doiV2(uint256 vao, uint256 raToiThieu) internal view returns (bytes memory) {
        address[] memory d = new address[](2);
        d[0] = address(tA);
        d[1] = address(tB);
        return abi.encode(DIA_CHI_NGUOI_GOI, vao, raToiThieu, d, true);
    }

    function test_LenhLoi() public {
        _capQuyenTrucTiep();
        console.log("LENH_LOI");
        bytes[] memory dv = new bytes[](2);
        dv[0] = _doiV2(E18, 100 * E18); // đòi 100 B cho 1 A: không đạt
        dv[1] = _doiV2(2 * E18, 0);
        // không có cờ: lỗi của lệnh 0 hủy cả giao dịch
        bytes memory lenh = abi.encodePacked(uint8(Commands.V2_SWAP_EXACT_IN), uint8(Commands.V2_SWAP_EXACT_IN));
        vm.prank(alice);
        vm.expectRevert(bytes4(keccak256("V2TooLittleReceived()")));
        ur.execute(lenh, dv, block.timestamp);
        console.log("doi_khong_dat_muc_toi_thieu V2TooLittleReceived");
        console.log("alice_con_A", tA.balanceOf(alice));
    }

    // Chữ ký là dữ liệu công khai trong mempool: người khác nộp trước thì lệnh permit của Alice thất bại.
    function test_PermitBiNopTruoc() public {
        (bytes memory lenh, bytes[] memory dv) = _baChang(10 * E18, 0);
        console.log("PERMIT_BI_NOP_TRUOC");
        (IAllowanceTransfer.PermitSingle memory p, bytes memory ck) = abi.decode(dv[0], (IAllowanceTransfer.PermitSingle, bytes));
        vm.prank(mallory);
        permit2.permit(alice, p, ck);
        _inHanMuc("sau_khi_mallory_nop", address(tA), address(ur));
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("ExecutionFailed(uint256,bytes)", 0, abi.encodePacked(bytes4(keccak256("InvalidNonce()")))));
        ur.execute(lenh, dv, block.timestamp);
        console.log("lenh_0a ExecutionFailed(0, InvalidNonce)");
        // cùng giao dịch, lệnh permit mang cờ cho phép lỗi
        lenh = abi.encodePacked(
            uint8(Commands.PERMIT2_PERMIT) | uint8(0x80), uint8(Commands.V2_SWAP_EXACT_IN), uint8(Commands.V3_SWAP_EXACT_IN), uint8(Commands.V4_SWAP)
        );
        console.log("commands", vm.toString(lenh));
        vm.prank(alice);
        ur.execute(lenh, dv, block.timestamp);
        console.log("alice_nhan_D", tD.balanceOf(alice));
    }

    function test_CoChoPhepLoi() public {
        _capQuyenTrucTiep();
        console.log("CO_CHO_PHEP_LOI");
        bytes[] memory dv = new bytes[](2);
        dv[0] = abi.encode(alice, address(tB), 5000 * E18); // BALANCE_CHECK_ERC20: Alice không có 5000 B
        dv[1] = _doiV2(2 * E18, 0);
        bytes memory lenh = abi.encodePacked(uint8(Commands.BALANCE_CHECK_ERC20), uint8(Commands.V2_SWAP_EXACT_IN));
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("ExecutionFailed(uint256,bytes)", 0, abi.encodePacked(bytes4(keccak256("BalanceTooLow()")))));
        ur.execute(lenh, dv, block.timestamp);
        console.log("lenh_0e_khong_co ExecutionFailed(0, BalanceTooLow)");
        // bật bit 7 của lệnh 0: lỗi bị bỏ qua, lệnh 1 vẫn chạy
        lenh = abi.encodePacked(uint8(Commands.BALANCE_CHECK_ERC20) | uint8(0x80), uint8(Commands.V2_SWAP_EXACT_IN));
        console.log("commands_co_co", vm.toString(lenh));
        uint256 a0 = tA.balanceOf(alice);
        uint256 b0 = tB.balanceOf(alice);
        vm.prank(alice);
        ur.execute(lenh, dv, block.timestamp);
        console.log("alice_tra_A", a0 - tA.balanceOf(alice));
        console.log("alice_nhan_B", tB.balanceOf(alice) - b0);
        _loiKhac(dv);
    }

    function _loiKhac(bytes[] memory dv) internal {
        bytes memory lenh = abi.encodePacked(uint8(Commands.V2_SWAP_EXACT_IN));
        vm.prank(alice);
        vm.expectRevert(bytes4(keccak256("LengthMismatch()")));
        ur.execute(lenh, dv, block.timestamp);
        console.log("mot_lenh_hai_dau_vao LengthMismatch");
        lenh = abi.encodePacked(uint8(Commands.V2_SWAP_EXACT_IN), uint8(Commands.V2_SWAP_EXACT_IN));
        vm.prank(alice);
        vm.expectRevert(bytes4(keccak256("TransactionDeadlinePassed()")));
        ur.execute(lenh, dv, block.timestamp - 1);
        console.log("qua_han TransactionDeadlinePassed");
        lenh = abi.encodePacked(uint8(0x07), uint8(Commands.V2_SWAP_EXACT_IN));
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("InvalidCommandType(uint256)", 7));
        ur.execute(lenh, dv, block.timestamp);
        console.log("lenh_07 InvalidCommandType(7)");
        // cờ cho phép lỗi không cứu được mã lệnh không tồn tại: lỗi này không đi qua biến success
        lenh = abi.encodePacked(uint8(0x87), uint8(Commands.V2_SWAP_EXACT_IN));
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("InvalidCommandType(uint256)", 7));
        ur.execute(lenh, dv, block.timestamp);
        console.log("lenh_87 InvalidCommandType(7)");
        // tương tự với lỗi của một lệnh đổi: mô-đun đổi hủy trực tiếp
        dv[0] = _doiV2(E18, 100 * E18);
        lenh = abi.encodePacked(uint8(Commands.V2_SWAP_EXACT_IN) | uint8(0x80), uint8(Commands.V2_SWAP_EXACT_IN));
        vm.prank(alice);
        vm.expectRevert(bytes4(keccak256("V2TooLittleReceived()")));
        ur.execute(lenh, dv, block.timestamp);
        console.log("lenh_88_doi_loi V2TooLittleReceived");
    }

    // ---------------------------------------------------------------- 6. kế hoạch con

    function test_KeHoachCon() public {
        _capQuyenTrucTiep();
        console.log("KE_HOACH_CON");
        // kế hoạch con: đổi 1 A, sau đó kiểm số dư không đạt. Lệnh đổi đã chạy cũng bị hoàn lại.
        bytes[] memory con = new bytes[](2);
        con[0] = _doiV2(E18, 0);
        con[1] = abi.encode(alice, address(tB), 5000 * E18);
        bytes memory lenhCon = abi.encodePacked(uint8(Commands.V2_SWAP_EXACT_IN), uint8(Commands.BALANCE_CHECK_ERC20));
        bytes[] memory dv = new bytes[](2);
        dv[0] = abi.encode(lenhCon, con);
        dv[1] = _doiV2(2 * E18, 0);
        bytes memory lenh = abi.encodePacked(uint8(Commands.EXECUTE_SUB_PLAN) | uint8(0x80), uint8(Commands.V2_SWAP_EXACT_IN));
        console.log("commands", vm.toString(lenh));
        uint256 a0 = tA.balanceOf(alice);
        vm.prank(alice);
        ur.execute(lenh, dv, block.timestamp);
        console.log("alice_tra_A", a0 - tA.balanceOf(alice));
        // không có cờ: lỗi của kế hoạch con được bọc hai lớp
        lenh = abi.encodePacked(uint8(Commands.EXECUTE_SUB_PLAN), uint8(Commands.V2_SWAP_EXACT_IN));
        bytes memory trong = abi.encodeWithSignature("ExecutionFailed(uint256,bytes)", 1, abi.encodePacked(bytes4(keccak256("BalanceTooLow()"))));
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("ExecutionFailed(uint256,bytes)", 0, trong));
        ur.execute(lenh, dv, block.timestamp);
        console.log("khong_co ExecutionFailed(0, ExecutionFailed(1, BalanceTooLow))");
        // gọi lại router từ bên ngoài khi router đang chạy bị khóa chặn: kiểm bằng hàm execute không hạn chót
        vm.prank(alice);
        ur.execute(abi.encodePacked(uint8(Commands.V2_SWAP_EXACT_IN)), _mot(_doiV2(E18, 0)));
        console.log("execute_khong_han_chot_goi_duoc_tu_ngoai true");
    }

    function _mot(bytes memory x) internal pure returns (bytes[] memory m) {
        m = new bytes[](1);
        m[0] = x;
    }

    // ---------------------------------------------------------------- 7. phí của giao diện

    function test_PhiGiaoDien() public {
        _capQuyenTrucTiep();
        console.log("PHI_GIAO_DIEN");
        bytes memory lenh = abi.encodePacked(uint8(Commands.V3_SWAP_EXACT_IN), uint8(Commands.PAY_PORTION), uint8(Commands.SWEEP));
        bytes[] memory dv = new bytes[](3);
        dv[0] = abi.encode(DIA_CHI_ROUTER, 10 * E18, uint256(0), abi.encodePacked(address(tB), uint24(3000), address(tC)), true);
        dv[1] = abi.encode(address(tC), erin, uint256(25));
        dv[2] = abi.encode(address(tC), DIA_CHI_NGUOI_GOI, 9 * E18);
        uint256 c0 = tC.balanceOf(alice);
        vm.prank(alice);
        ur.execute(lenh, dv, block.timestamp);
        console.log("erin_nhan_C", tC.balanceOf(erin));
        console.log("alice_nhan_C", tC.balanceOf(alice) - c0);
        console.log("router_con_C", tC.balanceOf(address(ur)));
    }

    // ---------------------------------------------------------------- 8. di chuyển vị thế từ v3 sang v4

    function _viTheV3() internal returns (uint256 tokenId, uint128 L) {
        (address t0, address t1) = address(tB) < address(tC) ? (address(tB), address(tC)) : (address(tC), address(tB));
        vm.startPrank(alice);
        tB.approve(address(npm), type(uint256).max);
        tC.approve(address(npm), type(uint256).max);
        (tokenId, L,,) = npm.mint(
            INonfungiblePositionManager.MintParams(t0, t1, 3000, -600, 600, 100 * E18, 100 * E18, 0, 0, alice, block.timestamp)
        );
        vm.stopPrank();
    }

    function _lenhDiChuyen(uint256 tokenId, uint128 L) internal view returns (bytes memory lenh, bytes[] memory dv) {
        lenh = abi.encodePacked(
            uint8(Commands.V3_POSITION_MANAGER_CALL),
            uint8(Commands.V3_POSITION_MANAGER_CALL),
            uint8(Commands.V3_POSITION_MANAGER_CALL),
            uint8(Commands.V4_POSITION_MANAGER_CALL)
        );
        dv = new bytes[](4);
        dv[0] = abi.encodeCall(
            INonfungiblePositionManager.decreaseLiquidity, (INonfungiblePositionManager.DecreaseLiquidityParams(tokenId, L, 0, 0, block.timestamp))
        );
        // token rút từ v3 đi thẳng tới PositionManager của v4
        dv[1] = abi.encodeCall(
            INonfungiblePositionManager.collect,
            (INonfungiblePositionManager.CollectParams(tokenId, address(posm), type(uint128).max, type(uint128).max))
        );
        dv[2] = abi.encodeCall(INonfungiblePositionManager.burn, (tokenId));
        bytes memory hd = abi.encodePacked(
            uint8(Actions.SETTLE), uint8(Actions.SETTLE), uint8(Actions.MINT_POSITION_FROM_DELTAS), uint8(Actions.TAKE_PAIR)
        );
        bytes[] memory ts = new bytes[](4);
        ts[0] = abi.encode(keyBC.currency0, SO_DU_HOP_DONG, false);
        ts[1] = abi.encode(keyBC.currency1, SO_DU_HOP_DONG, false);
        ts[2] = abi.encode(keyBC, int24(-1200), int24(1200), type(uint128).max, type(uint128).max, alice, bytes(""));
        ts[3] = abi.encode(keyBC.currency0, keyBC.currency1, alice);
        dv[3] = abi.encodeCall(IPositionManager.modifyLiquidities, (abi.encode(hd, ts), block.timestamp));
    }

    function test_DiChuyen() public {
        (uint256 tokenId, uint128 L) = _viTheV3();
        console.log("DI_CHUYEN");
        console.log("v3_token", tokenId);
        console.log("v3_thanh_khoan", uint256(L));
        (bytes memory lenh, bytes[] memory dv) = _lenhDiChuyen(tokenId, L);
        // Bob không có quyền trên token của Alice
        vm.prank(alice);
        npm.approve(address(ur), tokenId);
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("NotAuthorizedForToken(uint256)", tokenId));
        ur.execute(lenh, dv, block.timestamp);
        console.log("bob_di_chuyen_token_cua_alice NotAuthorizedForToken");
        uint256 b0 = tB.balanceOf(alice);
        uint256 c0 = tC.balanceOf(alice);
        uint256 moi = posm.nextTokenId();
        vm.prank(alice);
        ur.execute(lenh, dv, block.timestamp);
        console.log("v4_token", moi);
        console.log("v4_chu_la_alice", IERC721Toi(address(posm)).ownerOf(moi) == alice);
        console.log("v4_thanh_khoan", uint256(posm.getPositionLiquidity(moi)));
        console.log("alice_nhan_lai_B", tB.balanceOf(alice) - b0);
        console.log("alice_nhan_lai_C", tC.balanceOf(alice) - c0);
        console.log("posm_con_B", tB.balanceOf(address(posm)));
        console.log("posm_con_C", tC.balanceOf(address(posm)));
        vm.expectRevert();
        npm.ownerOf(tokenId);
        console.log("v3_token_da_huy true");
        _diChuyenSai(moi);
    }

    function _diChuyenSai(uint256 tokenV4) internal {
        // lệnh gọi PositionManager của v4 chỉ được tạo vị thế: giảm thanh khoản bị từ chối
        bytes[] memory ts = new bytes[](1);
        ts[0] = abi.encode(tokenV4, uint256(1), uint128(0), uint128(0), bytes(""));
        bytes memory goi =
            abi.encodeCall(IPositionManager.modifyLiquidities, (abi.encode(abi.encodePacked(uint8(Actions.DECREASE_LIQUIDITY)), ts), block.timestamp));
        vm.prank(alice);
        vm.expectRevert(bytes4(keccak256("OnlyMintAllowed()")));
        ur.execute(abi.encodePacked(uint8(Commands.V4_POSITION_MANAGER_CALL)), _mot(goi));
        console.log("giam_thanh_khoan_qua_router OnlyMintAllowed");
        // lệnh gọi NPM của v3 chỉ được giảm, thu, hủy: transferFrom bị từ chối
        goi = abi.encodeWithSignature("transferFrom(address,address,uint256)", alice, bob, uint256(1));
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("InvalidAction(bytes4)", bytes4(keccak256("transferFrom(address,address,uint256)"))));
        ur.execute(abi.encodePacked(uint8(Commands.V3_POSITION_MANAGER_CALL)), _mot(goi));
        console.log("transferFrom_qua_router InvalidAction");
    }

    // ---------------------------------------------------------------- 9. gas và vết

    function test_Gas() public {
        (bytes memory lenh, bytes[] memory dv) = _baChang(10 * E18, 0);
        vm.prank(alice);
        uint256 g = gasleft();
        ur.execute(lenh, dv, block.timestamp);
        g -= gasleft();
        console.log("GAS");
        console.log("gas_ba_chang", g);
        console.log("kich_thuoc_ma_router", address(ur).code.length);
        console.log("kich_thuoc_ma_permit2", address(permit2).code.length);
    }

    // NatSpec của _permitTransferFrom ghi "If to is the zero address, the tokens are sent to the spender".
    function test_NguoiNhanKhong() public {
        uint256 han = block.timestamp + 1 hours;
        ISignatureTransfer.PermitTransferFrom memory p =
            ISignatureTransfer.PermitTransferFrom(ISignatureTransfer.TokenPermissions(address(tA), 100 * E18), 77, han);
        bytes memory ck = _ky(KHOA_ALICE, _digest(_bamChuyen(address(tA), 100 * E18, bob, 77, han)));
        uint256 b0 = tA.balanceOf(bob);
        vm.prank(bob);
        permit2.permitTransferFrom(p, ISignatureTransfer.SignatureTransferDetails(address(0), 4 * E18), alice, ck);
        console.log("NGUOI_NHAN_KHONG");
        console.log("bob_nhan", tA.balanceOf(bob) - b0);
        console.log("dia_chi_0_nhan", tA.balanceOf(address(0)));
    }

    // Dùng cho vết lời gọi của mục "Thực hành: lần theo".
    function test_LanTheo() public {
        (bytes memory lenh, bytes[] memory dv) = _baChang(10 * E18, 0);
        vm.prank(alice);
        ur.execute(lenh, dv, block.timestamp);
    }
}
