// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {console2 as console} from "forge-std/console2.sol";
import {Test, Vm} from "forge-std/Test.sol";
import {stdError} from "forge-std/StdError.sol";
import "./CoBan.sol";

// Phép thử của Phụ lục B. Mỗi phép thử in các giá trị mà phụ lục dẫn lại.
contract CoBanTest is Test, INhanGoiLai {
    KhoDuLieu kho;
    Quy quy;
    bool goiLaiVaoRut;

    function setUp() public {
        kho = new KhoDuLieu();
        quy = new Quy();
    }

    function goiLai(uint256 luong) external {
        if (goiLaiVaoRut) Quy(msg.sender).rut(luong); // thử gọi lại rut khi rut chưa xong
    }

    function test_BoTriStorage() public {
        address ai = address(0xA11CE);
        kho.ghi(ai, 1000);
        console.log("BO_TRI_STORAGE");
        for (uint256 i = 0; i < 5; i++) {
            console.log("o", i);
            console.logBytes32(vm.load(address(kho), bytes32(i)));
        }
        bytes32 oMap = keccak256(abi.encode(ai, uint256(2)));
        bytes32 oMang = keccak256(abi.encode(uint256(3)));
        console.log("o cua soDu[0xA11CE] = keccak256(abi.encode(khoa, 2))");
        console.logBytes32(oMap);
        console.log("gia tri", uint256(vm.load(address(kho), oMap)));
        console.log("o cua mang[0] = keccak256(abi.encode(3))");
        console.logBytes32(oMang);
        console.log("gia tri", uint256(vm.load(address(kho), oMang)));
        assertEq(uint256(vm.load(address(kho), oMap)), 1000);
        assertEq(uint256(vm.load(address(kho), oMang)), 1000);
        assertEq(kho.docO(1), bytes32(uint256(4)));
        // ô 0: c (1 byte) | b (8 byte) | a (16 byte), tính từ byte thấp
        assertEq(uint256(vm.load(address(kho), 0)), (uint256(1) << 192) | (uint256(2) << 128) | 1);
    }

    function test_StorageVaMemory() public {
        kho.ghi(address(1), 1000);
        uint128 quaMemory = kho.suaQuaMemory();
        (uint128 sauMemory,,) = kho.viThe();
        kho.suaQuaStorage();
        (uint128 sauStorage,,) = kho.viThe();
        console.log("STORAGE_VA_MEMORY");
        console.log("ban sao memory sau khi cong 1", quaMemory);
        console.log("trang thai sau suaQuaMemory", sauMemory);
        console.log("trang thai sau suaQuaStorage", sauStorage);
        assertEq(quaMemory, 1001);
        assertEq(sauMemory, 1000);
        assertEq(sauStorage, 1001);
    }

    function test_ModifierVaLoi() public {
        quy.nap(100);
        console.log("MODIFIER_VA_LOI");
        // 1) rút quá số dư: lỗi có tham số
        bytes memory loi = abi.encodeWithSelector(Quy.KhongDu.selector, uint256(100), uint256(150));
        console.log("du lieu loi KhongDu(100, 150), do dai", loi.length);
        console.logBytes(loi);
        vm.expectRevert(loi);
        quy.rut(150);
        // 2) gọi lại rut trong lúc rut đang chạy: modifier khoaLai chặn
        goiLaiVaoRut = true;
        console.log("bo chon cua DangKhoa()");
        console.logBytes4(CoKhoa.DangKhoa.selector);
        vm.expectRevert(CoKhoa.DangKhoa.selector);
        quy.rut(10);
        // 3) không gọi lại: rút được
        goiLaiVaoRut = false;
        quy.rut(10);
        console.log("so du sau khi rut 10", quy.soDu(address(this)));
        assertEq(quy.soDu(address(this)), 90);
    }

    function test_SuKien() public {
        quy.nap(100);
        vm.recordLogs();
        quy.rut(30);
        Vm.Log[] memory nk = vm.getRecordedLogs();
        console.log("SU_KIEN");
        console.log("so ban ghi", nk.length);
        console.log("so topic", nk[0].topics.length);
        console.log("topic 0 = keccak256(DaRut(address,uint256))");
        console.logBytes32(nk[0].topics[0]);
        console.log("topic 1 = tham so indexed");
        console.logBytes32(nk[0].topics[1]);
        console.log("data = tham so khong indexed");
        console.logBytes(nk[0].data);
        assertEq(nk[0].topics[0], keccak256("DaRut(address,uint256)"));
        assertEq(nk[0].topics[1], bytes32(uint256(uint160(address(this)))));
        assertEq(abi.decode(nk[0].data, (uint256)), 30);
    }

    function test_KeThua() public {
        Quy q = new QuyCoPhi();
        q.nap(100);
        console.log("KE_THUA");
        console.log("Quy.nap(100) ->", _napVaoQuyGoc());
        console.log("QuyCoPhi.nap(100) ->", q.soDu(address(this)));
        assertEq(q.soDu(address(this)), 99);
    }

    function _napVaoQuyGoc() internal returns (uint256) {
        Quy q = new Quy();
        q.nap(100);
        return q.soDu(address(this));
    }

    function test_ThuVien() public pure {
        Gia g = ThuVienGia.tuSoNguyen(2);
        console.log("THU_VIEN");
        console.log("Gia.unwrap(tuSoNguyen(2)) = 2 * 2^96 =", Gia.unwrap(g));
        console.log("g.nhan(21) =", g.nhan(21));
        assertEq(Gia.unwrap(g), 2 * 2 ** 96);
        assertEq(g.nhan(21), 42);
    }

    function test_Unchecked() public {
        SoHoc s = new SoHoc();
        console.log("UNCHECKED");
        console.log("congKhongKiem(200, 100) =", s.congKhongKiem(200, 100));
        assertEq(s.congKhongKiem(200, 100), 44);
        console.log("du lieu loi cua congCoKiem(200, 100)");
        console.logBytes(stdError.arithmeticError);
        vm.expectRevert(stdError.arithmeticError);
        s.congCoKiem(200, 100);
    }

    function test_Transient() public {
        SoHoc s = new SoHoc();
        uint256 truoc = s.docTam();
        s.ghiTam(7);
        uint256 sau = s.docTam();
        console.log("TRANSIENT");
        console.log("tload truoc khi ghi", truoc);
        console.log("tload o loi goi sau, cung giao dich", sau);
        console.log("sload(0) cua hop dong", uint256(vm.load(address(s), 0)));
        assertEq(truoc, 0);
        assertEq(sau, 7);
        assertEq(uint256(vm.load(address(s), 0)), 0);
    }

    function test_Delegatecall() public {
        BoDem logic = new BoDem();
        UyQuyen u = new UyQuyen();
        u.tangQua(address(logic));
        console.log("DELEGATECALL");
        console.log("dem cua UyQuyen", u.dem());
        console.log("dem cua BoDem", logic.dem());
        console.log("nguoiGoi ghi trong UyQuyen la hop dong thu", u.nguoiGoi() == address(this));
        assertEq(u.dem(), 1);
        assertEq(logic.dem(), 0);
        assertEq(u.nguoiGoi(), address(this));
    }

    function test_MaHoaABI() public pure {
        bytes memory day = abi.encode(uint8(1), address(0xBEEF));
        bytes memory nen = abi.encodePacked(uint8(1), address(0xBEEF));
        bytes memory goi = abi.encodeWithSelector(Quy.rut.selector, uint256(30));
        console.log("MA_HOA_ABI");
        console.log("abi.encode(uint8 1, address 0xBEEF), do dai", day.length);
        console.logBytes(day);
        console.log("abi.encodePacked, do dai", nen.length);
        console.logBytes(nen);
        console.log("bo chon cua rut(uint256)");
        console.logBytes4(Quy.rut.selector);
        console.log("du lieu loi goi rut(30), do dai", goi.length);
        console.logBytes(goi);
        assertEq(day.length, 64);
        assertEq(nen.length, 21);
        assertEq(Quy.rut.selector, bytes4(keccak256("rut(uint256)")));
        (uint8 x, address y) = abi.decode(day, (uint8, address));
        assertEq(x, 1);
        assertEq(y, address(0xBEEF));
    }
}
