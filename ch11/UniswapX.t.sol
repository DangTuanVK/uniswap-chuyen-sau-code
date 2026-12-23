// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {ISignatureTransfer} from "permit2/src/interfaces/ISignatureTransfer.sol";
import {IUniswapV2Factory} from "v2-core/interfaces/IUniswapV2Factory.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {ERC20} from "solmate/src/tokens/ERC20.sol";
import {IReactor} from "uniswapx/interfaces/IReactor.sol";
import {IReactorCallback} from "uniswapx/interfaces/IReactorCallback.sol";
import {IValidationCallback} from "uniswapx/interfaces/IValidationCallback.sol";
import {OrderInfo, InputToken, OutputToken, ResolvedOrder, SignedOrder} from "uniswapx/base/ReactorStructs.sol";
import {DutchOrder, DutchInput, DutchOutput, DutchOrderLib} from "uniswapx/lib/DutchOrderLib.sol";
import {ExclusiveDutchOrder, ExclusiveDutchOrderLib} from "uniswapx/lib/ExclusiveDutchOrderLib.sol";
import {V2DutchOrder, CosignerData, V2DutchOrderLib} from "uniswapx/lib/V2DutchOrderLib.sol";
import {LimitOrder, LimitOrderLib} from "uniswapx/lib/LimitOrderLib.sol";
import {PriorityOrder, PriorityInput, PriorityOutput, PriorityCosignerData, PriorityOrderLib} from "uniswapx/lib/PriorityOrderLib.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

interface IQuoter {
    function quote(bytes memory order, bytes memory sig) external returns (ResolvedOrder memory result);
}

interface IPhi {
    function setProtocolFeeController(address c) external;
}

interface IPermit2Toi is ISignatureTransfer {
    function DOMAIN_SEPARATOR() external view returns (bytes32);
}

// Hợp đồng khớp lệnh mẫu của sách. Chưa qua kiểm toán: chỉ dùng trên chuỗi thử.
// Reactor chuyển token vào của lệnh tới hợp đồng này trước khi gọi reactorCallback. Trong lời gọi ngược,
// hợp đồng đổi token vào trên một pool v2 (nếu được yêu cầu) và cấp quyền để reactor lấy token ra.
contract NguoiKhopMau is IReactorCallback {
    address public immutable chu;
    IUniswapV2Pair public immutable cap;
    mapping(address => bool) public reactorHopLe;

    constructor(IUniswapV2Pair _cap) {
        chu = msg.sender;
        cap = _cap;
    }

    function datReactor(address r) external {
        require(msg.sender == chu, "khong phai chu");
        reactorHopLe[r] = true;
    }

    function khop(IReactor reactor, SignedOrder calldata lenh, bool quaPool) external {
        require(msg.sender == chu, "khong phai chu");
        reactor.executeWithCallback(lenh, abi.encode(quaPool));
    }

    function khopLo(IReactor reactor, SignedOrder[] calldata ds) external {
        require(msg.sender == chu, "khong phai chu");
        reactor.executeBatchWithCallback(ds, abi.encode(false));
    }

    function reactorCallback(ResolvedOrder[] memory ds, bytes memory duLieu) external {
        require(reactorHopLe[msg.sender], "khong phai reactor");
        bool quaPool = abi.decode(duLieu, (bool));
        for (uint256 i = 0; i < ds.length; i++) {
            if (quaPool) _doiTrenPool(address(ds[i].input.token), ds[i].input.amount);
            for (uint256 j = 0; j < ds[i].outputs.length; j++) {
                TokenThu(ds[i].outputs[j].token).approve(msg.sender, type(uint256).max);
            }
        }
    }

    // đổi toàn bộ lượng vào trên pool v2, theo công thức tích không đổi với phí 0,3%
    function _doiTrenPool(address tokenVao, uint256 vao) internal {
        (uint256 r0, uint256 r1,) = cap.getReserves();
        bool vaoLa0 = tokenVao == cap.token0();
        (uint256 rVao, uint256 rRa) = vaoLa0 ? (r0, r1) : (r1, r0);
        uint256 ra = (vao * 997 * rRa) / (rVao * 1000 + vao * 997);
        TokenThu(tokenVao).transfer(address(cap), vao);
        cap.swap(vaoLa0 ? 0 : ra, vaoLa0 ? ra : 0, address(this), "");
    }
}

// Bộ điều khiển phí thử: thu một số phần vạn của mỗi đầu ra.
contract PhiThu {
    uint256 public immutable phanVan;
    address public immutable nguoiNhan;

    constructor(uint256 _phanVan, address _nguoiNhan) {
        phanVan = _phanVan;
        nguoiNhan = _nguoiNhan;
    }

    function getFeeOutputs(ResolvedOrder memory lenh) external view returns (OutputToken[] memory kq) {
        kq = new OutputToken[](1);
        kq[0] = OutputToken(lenh.outputs[0].token, lenh.outputs[0].amount * phanVan / 10_000, nguoiNhan);
    }
}

// Ví dụ của chương 11: năm reactor của UniswapX (thẻ v2.1.0) trên Permit2 thật. Alice bán 10 A lấy B bằng
// một lệnh đã ký; người khớp là Bob (khớp trực tiếp bằng B có sẵn) hoặc hợp đồng NguoiKhopMau (lấy B từ
// pool v2 có 1000 A và 2000 B).
// Chạy: ./tao-remapping.sh && forge test --match-path 'ch11/UniswapX.t.sol' -vv
contract UniswapXTest is Test {
    using DutchOrderLib for DutchOrder;
    using ExclusiveDutchOrderLib for ExclusiveDutchOrder;
    using V2DutchOrderLib for V2DutchOrder;
    using LimitOrderLib for LimitOrder;
    using PriorityOrderLib for PriorityOrder;

    uint256 constant E18 = 1e18;
    uint256 constant T0 = 1_800_000_000;
    uint256 constant KHOA_ALICE = 0xA11CE;
    uint256 constant KHOA_DAVE = 0xDA7E;
    uint256 constant KHOA_COSIGNER = 0xC051;

    bytes32 constant DOMAIN_TYPEHASH = keccak256("EIP712Domain(string name,uint256 chainId,address verifyingContract)");
    bytes32 constant TOKEN_PERMISSIONS_TYPEHASH = keccak256("TokenPermissions(address token,uint256 amount)");
    string constant PHAN_DAU_NHAN_CHUNG =
        "PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline,";
    bytes constant KIEU_ORDER_INFO =
        "OrderInfo(address reactor,address swapper,uint256 nonce,uint256 deadline,address additionalValidationContract,bytes additionalValidationData)";
    bytes constant KIEU_DUTCH_OUTPUT = "DutchOutput(address token,uint256 startAmount,uint256 endAmount,address recipient)";
    bytes constant KIEU_DUTCH_ORDER =
        "DutchOrder(OrderInfo info,uint256 decayStartTime,uint256 decayEndTime,address inputToken,uint256 inputStartAmount,uint256 inputEndAmount,DutchOutput[] outputs)";

    IPermit2Toi permit2;
    IReactor rDutch;
    IReactor rDocQuyen;
    IReactor rV2;
    IReactor rLimit;
    IReactor rPriority;
    IQuoter quoter;
    IUniswapV2Pair cap;
    NguoiKhopMau nguoiKhop;
    TokenThu tA;
    TokenThu tB;
    address alice;
    address dave;
    address cosigner;
    address bob = address(0xB0B);
    address carol = address(0xCA401);
    address quy = address(0xFEE);

    function setUp() public {
        vm.warp(T0);
        alice = vm.addr(KHOA_ALICE);
        dave = vm.addr(KHOA_DAVE);
        cosigner = vm.addr(KHOA_COSIGNER);
        tA = new TokenThu("A", "A");
        tB = new TokenThu("B", "B");
        permit2 = IPermit2Toi(deployCode("Permit2.sol:Permit2"));
        bytes memory ts = abi.encode(address(permit2), address(this));
        rDutch = IReactor(deployCode("DutchOrderReactor.sol:DutchOrderReactor", ts));
        rDocQuyen = IReactor(deployCode("ExclusiveDutchOrderReactor.sol:ExclusiveDutchOrderReactor", ts));
        rV2 = IReactor(deployCode("V2DutchOrderReactor.sol:V2DutchOrderReactor", ts));
        rLimit = IReactor(deployCode("LimitOrderReactor.sol:LimitOrderReactor", ts));
        rPriority = IReactor(deployCode("PriorityOrderReactor.sol:PriorityOrderReactor", ts));
        quoter = IQuoter(deployCode("OrderQuoter.sol:OrderQuoter"));
        _dungV2();
        nguoiKhop = new NguoiKhopMau(cap);
        address[5] memory rs = [address(rDutch), address(rDocQuyen), address(rV2), address(rLimit), address(rPriority)];
        address[3] memory ks = [bob, carol, address(quoter)];
        for (uint256 i = 0; i < 5; i++) {
            nguoiKhop.datReactor(rs[i]);
            // người khớp trực tiếp cấp quyền B (và A) cho từng reactor
            for (uint256 j = 0; j < 3; j++) {
                vm.startPrank(ks[j]);
                tA.approve(rs[i], type(uint256).max);
                tB.approve(rs[i], type(uint256).max);
                vm.stopPrank();
            }
        }
        tA.duc(alice, 1000 * E18);
        tB.duc(dave, 1000 * E18);
        tA.duc(bob, 1000 * E18);
        tB.duc(bob, 1000 * E18);
        tB.duc(carol, 1000 * E18);
        tB.duc(address(quoter), 1000 * E18);
        // người đặt lệnh chỉ cần một việc trên chuỗi: cấp quyền cho Permit2
        vm.prank(alice);
        tA.approve(address(permit2), type(uint256).max);
        vm.prank(dave);
        tB.approve(address(permit2), type(uint256).max);
        vm.label(address(tA), "TokenA");
        vm.label(address(tB), "TokenB");
        vm.label(address(permit2), "Permit2");
        vm.label(address(rDutch), "DutchOrderReactor");
        vm.label(address(nguoiKhop), "NguoiKhopMau");
        vm.label(address(cap), "PairV2");
        vm.label(alice, "Alice");
        vm.label(bob, "Bob");
    }

    function _dungV2() internal {
        string memory json = vm.readFile("thuvien/v2/ban-dung/UniswapV2Factory.json");
        bytes memory ma = abi.encodePacked(vm.parseBytes(string.concat("0x", vm.parseJsonString(json, ".evm.bytecode.object"))), abi.encode(address(0)));
        address a;
        assembly {
            a := create(0, add(ma, 0x20), mload(ma))
        }
        cap = IUniswapV2Pair(IUniswapV2Factory(a).createPair(address(tA), address(tB)));
        tA.duc(address(cap), 1000 * E18);
        tB.duc(address(cap), 2000 * E18);
        cap.mint(address(this));
    }

    // ---------------------------------------------------------------- dựng và ký lệnh

    function _info(IReactor r, address nguoiDat, uint256 soNgauNhien) internal pure returns (OrderInfo memory) {
        return OrderInfo(r, nguoiDat, soNgauNhien, T0 + 200, IValidationCallback(address(0)), bytes(""));
    }

    function _dauRa(uint256 dau, uint256 cuoi, address nguoiNhan) internal view returns (DutchOutput[] memory m) {
        m = new DutchOutput[](1);
        m[0] = DutchOutput(address(tB), dau, cuoi, nguoiNhan);
    }

    // lệnh của ví dụ: Alice bán 10 A; lượng B đòi giảm tuyến tính từ 20 xuống 19 trong 100 giây
    function _lenhDutch(uint256 soNgauNhien) internal view returns (DutchOrder memory) {
        return DutchOrder(
            _info(rDutch, alice, soNgauNhien), T0, T0 + 100, DutchInput(ERC20(address(tA)), 10 * E18, 10 * E18), _dauRa(20 * E18, 19 * E18, alice)
        );
    }

    // mã băm EIP-712 của lệnh Dutch, tính tay theo công thức của chương 10
    function _bamDutch(DutchOrder memory l) internal pure returns (bytes32 bamInfo, bytes32 bamDauRa, bytes32 bamLenh) {
        bamInfo = keccak256(
            abi.encode(
                keccak256(KIEU_ORDER_INFO),
                l.info.reactor,
                l.info.swapper,
                l.info.nonce,
                l.info.deadline,
                l.info.additionalValidationContract,
                keccak256(l.info.additionalValidationData)
            )
        );
        bytes32 bamMot = keccak256(
            abi.encode(keccak256(KIEU_DUTCH_OUTPUT), l.outputs[0].token, l.outputs[0].startAmount, l.outputs[0].endAmount, l.outputs[0].recipient)
        );
        bamDauRa = keccak256(abi.encodePacked(bamMot)); // mảng một phần tử
        bytes32 kieuLenh = keccak256(abi.encodePacked(KIEU_DUTCH_ORDER, KIEU_DUTCH_OUTPUT, KIEU_ORDER_INFO));
        bamLenh = keccak256(
            abi.encode(kieuLenh, bamInfo, l.decayStartTime, l.decayEndTime, l.input.token, l.input.startAmount, l.input.endAmount, bamDauRa)
        );
    }

    // digest mà người đặt lệnh ký: một PermitWitnessTransferFrom của Permit2 với lệnh làm nhân chứng
    function _digest(address token, uint256 toiDa, address reactor, uint256 soNgauNhien, uint256 han, bytes32 bamLenh, string memory kieu)
        internal
        view
        returns (bytes32)
    {
        bytes32 kieuNhanChung = keccak256(abi.encodePacked(PHAN_DAU_NHAN_CHUNG, kieu));
        bytes32 bamQuyen = keccak256(abi.encode(TOKEN_PERMISSIONS_TYPEHASH, token, toiDa));
        bytes32 bam = keccak256(abi.encode(kieuNhanChung, bamQuyen, reactor, soNgauNhien, han, bamLenh));
        return keccak256(abi.encodePacked("\x19\x01", permit2.DOMAIN_SEPARATOR(), bam));
    }

    function _ky(uint256 khoa, bytes32 digest) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(khoa, digest);
        return abi.encodePacked(r, s, v);
    }

    function _kyDutch(DutchOrder memory l) internal view returns (SignedOrder memory) {
        (,, bytes32 bam) = _bamDutch(l);
        bytes32 d = _digest(address(l.input.token), l.input.endAmount, address(l.info.reactor), l.info.nonce, l.info.deadline, bam, DutchOrderLib.PERMIT2_ORDER_TYPE);
        return SignedOrder(abi.encode(l), _ky(l.info.swapper == alice ? KHOA_ALICE : KHOA_DAVE, d));
    }

    // ---------------------------------------------------------------- 1. ký một lệnh

    function test_Ky() public {
        DutchOrder memory l = _lenhDutch(1);
        (bytes32 bamInfo, bytes32 bamDauRa, bytes32 bamLenh) = _bamDutch(l);
        string memory kieu = DutchOrderLib.PERMIT2_ORDER_TYPE;
        bytes32 d = _digest(address(tA), 10 * E18, address(rDutch), 1, T0 + 200, bamLenh, kieu);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(KHOA_ALICE, d);
        console.log("KY");
        console.log("chainid", block.chainid);
        console.log("permit2", address(permit2));
        console.log("reactor", address(rDutch));
        console.log("alice", alice);
        console.log("tokenA", address(tA));
        console.log("tokenB", address(tB));
        console.log("kieu_nhan_chung", kieu);
        console.log("bam_info", vm.toString(bamInfo));
        console.log("bam_dau_ra", vm.toString(bamDauRa));
        console.log("bam_lenh", vm.toString(bamLenh));
        console.log("bam_lenh_khop_thu_vien", bamLenh == l.hash());
        console.log("domain_separator", vm.toString(permit2.DOMAIN_SEPARATOR()));
        console.log("digest", vm.toString(d));
        console.log("v", uint256(v));
        console.log("r", vm.toString(r));
        console.log("s", vm.toString(s));
        console.log("do_dai_lenh_ma_hoa", abi.encode(l).length);
        // người khớp sửa lệnh: hạ lượng B cuối xuống 18
        l.outputs[0].endAmount = 18 * E18;
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("InvalidSigner()")));
        rDutch.execute(SignedOrder(abi.encode(l), abi.encodePacked(r, s, v)));
        console.log("sua_luong_cuoi InvalidSigner");
        // lệnh ghi reactor khác trong OrderInfo, nộp cho reactor Dutch
        l.outputs[0].endAmount = 19 * E18;
        l.info.reactor = rLimit;
        (,, bytes32 bamKhac) = _bamDutch(l);
        bytes memory ck = _ky(KHOA_ALICE, _digest(address(tA), 10 * E18, address(rDutch), 1, T0 + 200, bamKhac, kieu));
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("InvalidReactor()")));
        rDutch.execute(SignedOrder(abi.encode(l), ck));
        console.log("reactor_trong_lenh_khac_reactor_nhan InvalidReactor");
    }

    // ---------------------------------------------------------------- 2. lượng đòi theo thời gian

    function test_PhanRa() public {
        SignedOrder memory lenh = _kyDutch(_lenhDutch(1));
        console.log("PHAN_RA");
        uint256[7] memory ts = [uint256(0), 10, 26, 50, 99, 100, 200];
        for (uint256 i = 0; i < 7; i++) {
            vm.warp(T0 + ts[i]);
            ResolvedOrder memory kq = quoter.quote(lenh.order, lenh.sig);
            console.log(string.concat("t ", vm.toString(ts[i]), " dau_vao ", vm.toString(kq.input.amount), " dau_ra ", vm.toString(kq.outputs[0].amount)));
        }
        vm.warp(T0 + 201);
        vm.expectRevert(abi.encodeWithSignature("SignatureExpired(uint256)", T0 + 200));
        quoter.quote(lenh.order, lenh.sig);
        console.log("t 201 SignatureExpired");
        vm.warp(T0 - 50);
        ResolvedOrder memory truoc = quoter.quote(lenh.order, lenh.sig);
        console.log("truoc_khi_bat_dau_dau_ra", truoc.outputs[0].amount);
        // báo giá không tiêu nonce
        console.log("bitmap_cua_alice", permit2.nonceBitmap(alice, 0));
    }

    // ---------------------------------------------------------------- 3. khớp trực tiếp

    function test_KhopTrucTiep() public {
        SignedOrder memory lenh = _kyDutch(_lenhDutch(1));
        vm.warp(T0 + 50);
        console.log("KHOP_TRUC_TIEP");
        uint256 gas = gasleft();
        vm.prank(bob);
        rDutch.execute(lenh);
        gas -= gasleft();
        console.log("alice_tra_A", 1000 * E18 - tA.balanceOf(alice));
        console.log("alice_nhan_B", tB.balanceOf(alice));
        console.log("bob_nhan_A", tA.balanceOf(bob) - 1000 * E18);
        console.log("bob_tra_B", 1000 * E18 - tB.balanceOf(bob));
        console.log("gas_khop_truc_tiep", gas);
        console.log("bitmap_cua_alice", permit2.nonceBitmap(alice, 0));
        console.log("alice_con_ETH", alice.balance);
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("InvalidNonce()")));
        rDutch.execute(lenh);
        console.log("khop_lan_hai InvalidNonce");
    }

    // ---------------------------------------------------------------- 4. khớp bằng thanh khoản của pool v2

    function test_KhopQuaPool() public {
        SignedOrder memory lenh = _kyDutch(_lenhDutch(1));
        console.log("KHOP_QUA_POOL");
        // t = 10: lệnh đòi 19,9 B, pool chỉ đổi được 19,743 B
        vm.warp(T0 + 10);
        vm.expectRevert();
        nguoiKhop.khop(rDutch, lenh, true);
        console.log("t_10_khop_that_bai true");
        console.log("alice_con_A", tA.balanceOf(alice));
        // t = 26: lệnh đòi 19,74 B
        vm.warp(T0 + 26);
        uint256 gas = gasleft();
        nguoiKhop.khop(rDutch, lenh, true);
        gas -= gasleft();
        console.log("t_26_alice_nhan_B", tB.balanceOf(alice));
        console.log("nguoi_khop_con_A", tA.balanceOf(address(nguoiKhop)));
        console.log("nguoi_khop_loi_B", tB.balanceOf(address(nguoiKhop)));
        (uint256 r0, uint256 r1,) = cap.getReserves();
        console.log("v2_du_tru_A", address(tA) < address(tB) ? r0 : r1);
        console.log("v2_du_tru_B", address(tA) < address(tB) ? r1 : r0);
        console.log("gas_khop_qua_pool", gas);
    }

    // ---------------------------------------------------------------- 5. độc quyền

    function _lenhDocQuyen(uint256 soNgauNhien, uint256 ghiDe) internal view returns (SignedOrder memory) {
        // Bob có quyền khớp riêng tới T0 + 30; lượng đòi bắt đầu giảm từ đó
        ExclusiveDutchOrder memory l = ExclusiveDutchOrder(
            _info(rDocQuyen, alice, soNgauNhien),
            T0 + 30,
            T0 + 130,
            bob,
            ghiDe,
            DutchInput(ERC20(address(tA)), 10 * E18, 10 * E18),
            _dauRa(20 * E18, 19 * E18, alice)
        );
        bytes32 d = _digest(address(tA), 10 * E18, address(rDocQuyen), soNgauNhien, T0 + 200, l.hash(), ExclusiveDutchOrderLib.PERMIT2_ORDER_TYPE);
        return SignedOrder(abi.encode(l), _ky(KHOA_ALICE, d));
    }

    function test_DocQuyen() public {
        console.log("DOC_QUYEN");
        SignedOrder memory chat = _lenhDocQuyen(1, 0);
        vm.warp(T0 + 10);
        vm.prank(carol);
        vm.expectRevert(bytes4(keccak256("NoExclusiveOverride()")));
        rDocQuyen.execute(chat);
        console.log("carol_trong_thoi_gian_doc_quyen NoExclusiveOverride");
        vm.prank(bob);
        rDocQuyen.execute(chat);
        console.log("bob_khop_alice_nhan_B", tB.balanceOf(alice));
        // lệnh thứ hai cho phép vượt quyền nếu trả thêm 100 phần vạn
        SignedOrder memory mem = _lenhDocQuyen(2, 100);
        uint256 b0 = tB.balanceOf(alice);
        vm.prank(carol);
        rDocQuyen.execute(mem);
        console.log("carol_vuot_quyen_alice_nhan_B", tB.balanceOf(alice) - b0);
        // sau thời gian độc quyền, ai cũng khớp được theo lượng đang giảm
        SignedOrder memory ba = _lenhDocQuyen(3, 0);
        vm.warp(T0 + 80);
        b0 = tB.balanceOf(alice);
        vm.prank(carol);
        rDocQuyen.execute(ba);
        console.log("carol_sau_doc_quyen_t_80_alice_nhan_B", tB.balanceOf(alice) - b0);
    }

    // ---------------------------------------------------------------- 6. lệnh Dutch V2 với người đồng ký

    function _lenhV2(uint256 soNgauNhien, uint256 raDongKy, uint256 khoaDongKy) internal view returns (SignedOrder memory) {
        // Alice ký mức sàn: tối thiểu 19,5 B giảm về 19 B. Người đồng ký điền thời gian, người độc quyền và mức đầu
        uint256[] memory ra = new uint256[](1);
        ra[0] = raDongKy;
        V2DutchOrder memory l = V2DutchOrder(
            _info(rV2, alice, soNgauNhien),
            cosigner,
            DutchInput(ERC20(address(tA)), 10 * E18, 10 * E18),
            _dauRa(195 * E18 / 10, 19 * E18, alice),
            CosignerData(T0 + 30, T0 + 130, bob, 0, 0, ra),
            bytes("")
        );
        bytes32 bam = l.hash();
        l.cosignature = _ky(khoaDongKy, keccak256(abi.encodePacked(bam, abi.encode(l.cosignerData))));
        bytes32 d = _digest(address(tA), 10 * E18, address(rV2), soNgauNhien, T0 + 200, bam, V2DutchOrderLib.PERMIT2_ORDER_TYPE);
        return SignedOrder(abi.encode(l), _ky(KHOA_ALICE, d));
    }

    function test_DongKy() public {
        console.log("DONG_KY");
        vm.warp(T0 + 10);
        SignedOrder memory lenh = _lenhV2(1, 199 * E18 / 10, KHOA_COSIGNER);
        console.log("alice_ky_muc_dau", 195 * E18 / 10);
        console.log("do_dai_lenh_ma_hoa", lenh.order.length);
        vm.prank(bob);
        rV2.execute(lenh);
        console.log("bob_khop_alice_nhan_B", tB.balanceOf(alice));
        // người đồng ký hạ mức đầu xuống dưới mức Alice ký
        lenh = _lenhV2(2, 194 * E18 / 10, KHOA_COSIGNER);
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("InvalidCosignerOutput()")));
        rV2.execute(lenh);
        console.log("dong_ky_ha_muc InvalidCosignerOutput");
        // chữ ký đồng ký của khóa khác
        lenh = _lenhV2(2, 199 * E18 / 10, KHOA_DAVE);
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("InvalidCosignature()")));
        rV2.execute(lenh);
        console.log("khoa_khac_dong_ky InvalidCosignature");
        // lượng 0 của người đồng ký: giữ mức Alice ký
        lenh = _lenhV2(2, 0, KHOA_COSIGNER);
        vm.warp(T0 + 40);
        ResolvedOrder memory kq = quoter.quote(lenh.order, lenh.sig);
        console.log("dong_ky_0_t_40_dau_ra", kq.outputs[0].amount);
    }

    // ---------------------------------------------------------------- 7. lệnh giới hạn và khớp hai lệnh với nhau

    function _lenhLimit(uint256 khoa, address nguoiDat, TokenThu vao, uint256 luongVao, TokenThu ra, uint256 luongRa) internal view returns (SignedOrder memory) {
        OutputToken[] memory m = new OutputToken[](1);
        m[0] = OutputToken(address(ra), luongRa, nguoiDat);
        LimitOrder memory l = LimitOrder(_info(rLimit, nguoiDat, 1), InputToken(ERC20(address(vao)), luongVao, luongVao), m);
        bytes32 d = _digest(address(vao), luongVao, address(rLimit), 1, T0 + 200, l.hash(), LimitOrderLib.PERMIT2_ORDER_TYPE);
        return SignedOrder(abi.encode(l), _ky(khoa, d));
    }

    function test_KhopHaiLenh() public {
        console.log("KHOP_HAI_LENH");
        SignedOrder[] memory ds = new SignedOrder[](2);
        ds[0] = _lenhLimit(KHOA_ALICE, alice, tA, 10 * E18, tB, 195 * E18 / 10); // Alice: 10 A lấy 19,5 B
        ds[1] = _lenhLimit(KHOA_DAVE, dave, tB, 20 * E18, tA, 99 * E18 / 10); // Dave: 20 B lấy 9,9 A
        nguoiKhop.khopLo(rLimit, ds);
        console.log("alice_nhan_B", tB.balanceOf(alice));
        console.log("dave_nhan_A", tA.balanceOf(dave));
        console.log("nguoi_khop_loi_A", tA.balanceOf(address(nguoiKhop)));
        console.log("nguoi_khop_loi_B", tB.balanceOf(address(nguoiKhop)));
        (uint256 r0, uint256 r1,) = cap.getReserves();
        console.log("pool_v2_khong_doi", r0 + r1 == 3000 * E18);
    }

    // ---------------------------------------------------------------- 8. lệnh ưu tiên

    function _lenhUuTien(uint256 soNgauNhien) internal view returns (SignedOrder memory) {
        PriorityOutput[] memory m = new PriorityOutput[](1);
        // mỗi wei phí ưu tiên vượt mức nền cộng thêm 1 phần mười triệu vào lượng ra
        m[0] = PriorityOutput(address(tB), 195 * E18 / 10, 1, alice);
        PriorityOrder memory l = PriorityOrder(
            _info(rPriority, alice, soNgauNhien),
            address(0),
            100, // auctionStartBlock
            1000, // baselinePriorityFeeWei
            PriorityInput(ERC20(address(tA)), 10 * E18, 0),
            m,
            PriorityCosignerData(0),
            bytes("")
        );
        bytes32 d = _digest(address(tA), 10 * E18, address(rPriority), soNgauNhien, T0 + 200, l.hash(), PriorityOrderLib.PERMIT2_ORDER_TYPE);
        return SignedOrder(abi.encode(l), _ky(KHOA_ALICE, d));
    }

    function test_UuTien() public {
        console.log("UU_TIEN");
        SignedOrder memory lenh = _lenhUuTien(1);
        vm.fee(1 gwei); // phí cơ sở của khối
        vm.roll(99);
        vm.txGasPrice(1 gwei + 51_000);
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("OrderNotFillable()")));
        rPriority.execute(lenh);
        console.log("khoi_99 OrderNotFillable");
        vm.roll(100);
        vm.txGasPrice(1 gwei - 1);
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("InvalidGasPrice()")));
        rPriority.execute(lenh);
        console.log("gia_gas_duoi_phi_co_so InvalidGasPrice");
        uint256[3] memory uuTien = [uint256(500), 51_000, 201_000];
        for (uint256 i = 0; i < 3; i++) {
            vm.txGasPrice(1 gwei + uuTien[i]);
            ResolvedOrder memory kq = quoter.quote(lenh.order, lenh.sig);
            console.log(string.concat("phi_uu_tien ", vm.toString(uuTien[i]), " dau_ra ", vm.toString(kq.outputs[0].amount)));
        }
        vm.txGasPrice(1 gwei + 51_000);
        vm.prank(bob);
        rPriority.execute(lenh);
        console.log("bob_khop_alice_nhan_B", tB.balanceOf(alice));
        vm.prank(bob);
        vm.expectRevert(bytes4(keccak256("OrderAlreadyFilled()")));
        rPriority.execute(lenh);
        console.log("khop_lan_hai OrderAlreadyFilled");
    }

    // ---------------------------------------------------------------- 9. phí giao thức

    function test_PhiGiaoThuc() public {
        console.log("PHI_GIAO_THUC");
        SignedOrder memory lenh = _kyDutch(_lenhDutch(1));
        vm.warp(T0 + 50);
        IPhi(address(rDutch)).setProtocolFeeController(address(new PhiThu(5, quy)));
        ResolvedOrder memory kq = quoter.quote(lenh.order, lenh.sig);
        console.log("so_dau_ra", kq.outputs.length);
        uint256 b0 = tB.balanceOf(bob);
        vm.prank(bob);
        rDutch.execute(lenh);
        console.log("alice_nhan_B", tB.balanceOf(alice));
        console.log("quy_nhan_B", tB.balanceOf(quy));
        console.log("bob_tra_B", b0 - tB.balanceOf(bob));
        // bộ điều khiển đòi 6 phần vạn
        SignedOrder memory hai = _kyDutch(_lenhDutch(2));
        IPhi(address(rDutch)).setProtocolFeeController(address(new PhiThu(6, quy)));
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("FeeTooLarge(address,uint256,address)", address(tB), 195 * E18 / 10 * 6 / 10_000, quy));
        rDutch.execute(hai);
        console.log("phi_6_phan_van FeeTooLarge");
        // chỉ chủ của reactor đổi được bộ điều khiển
        vm.prank(bob);
        vm.expectRevert(bytes("UNAUTHORIZED"));
        IPhi(address(rDutch)).setProtocolFeeController(address(0));
        console.log("bob_doi_bo_dieu_khien UNAUTHORIZED");
    }

    // ---------------------------------------------------------------- 10. vết

    // Dùng cho vết lời gọi của mục "Thực hành: lần theo".
    function test_LanTheo() public {
        SignedOrder memory lenh = _kyDutch(_lenhDutch(1));
        vm.warp(T0 + 26);
        nguoiKhop.khop(rDutch, lenh, true);
    }
}
