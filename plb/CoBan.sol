// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Các hợp đồng nhỏ của Phụ lục B: mỗi hợp đồng minh họa một nhóm cú pháp Solidity mà mã Uniswap dùng.
// Chỉ để học cú pháp trên chuỗi thử; không phải mã sản phẩm.

// ---------------------------------------------------------------- 1. Kiểu dữ liệu và bố trí storage
contract KhoDuLieu {
    uint128 public a = 1; // ô 0, 16 byte thấp
    uint64 public b = 2; // ô 0, 8 byte kế tiếp
    bool public c = true; // ô 0, 1 byte kế tiếp
    uint256 public d = 4; // ô 1: không còn chỗ trong ô 0
    mapping(address => uint256) public soDu; // ô 2: chỉ giữ chỗ, dữ liệu ở keccak256(khóa, 2)
    uint256[] public mang; // ô 3: độ dài; phần tử ở keccak256(3) trở đi

    struct ViThe {
        uint128 thanhKhoan;
        int24 tickDuoi;
        int24 tickTren;
    }

    ViThe public viThe; // ô 4: ba trường xếp chung một ô

    function ghi(address ai, uint256 v) external {
        soDu[ai] = v;
        mang.push(v);
        viThe = ViThe(uint128(v), -60, 60);
    }

    // Biến storage là tham chiếu tới ô nhớ lâu dài: phép gán ghi thẳng vào trạng thái.
    function suaQuaStorage() external {
        ViThe storage p = viThe;
        p.thanhKhoan += 1;
    }

    // Biến memory là bản sao: phép gán không đổi trạng thái.
    function suaQuaMemory() external view returns (uint128) {
        ViThe memory p = viThe;
        p.thanhKhoan += 1;
        return p.thanhKhoan;
    }

    // Đọc một ô storage bằng assembly.
    function docO(uint256 o) external view returns (bytes32 v) {
        assembly {
            v := sload(o)
        }
    }
}

// ---------------------------------------------------------------- 2. Modifier, kế thừa, sự kiện, lỗi
interface INhanGoiLai {
    function goiLai(uint256 luong) external;
}

abstract contract CoKhoa {
    error DangKhoa();

    bool private khoa;

    modifier khoaLai() {
        if (khoa) revert DangKhoa();
        khoa = true;
        _; // thân hàm được chèn vào đây
        khoa = false;
    }
}

contract Quy is CoKhoa {
    event DaRut(address indexed ai, uint256 luong);

    error KhongDu(uint256 co, uint256 can);

    mapping(address => uint256) public soDu;

    function nap(uint256 luong) external virtual {
        soDu[msg.sender] += luong;
    }

    function rut(uint256 luong) external khoaLai {
        uint256 co = soDu[msg.sender];
        if (co < luong) revert KhongDu(co, luong);
        soDu[msg.sender] = co - luong;
        emit DaRut(msg.sender, luong);
        INhanGoiLai(msg.sender).goiLai(luong); // gọi ngược về người gọi, như callback của pool v3
    }
}

contract QuyCoPhi is Quy {
    // override: thay hàm nap của hợp đồng cha; hàm cha phải khai báo virtual
    function nap(uint256 luong) external override {
        soDu[msg.sender] += luong - luong / 100;
    }
}

// ---------------------------------------------------------------- 3. Thư viện, using for, kiểu do người dùng định nghĩa
type Gia is uint160; // căn giá dạng Q64.96, như SqrtPriceX96 của v3 và v4

library ThuVienGia {
    uint256 internal constant Q96 = 2 ** 96;

    function tuSoNguyen(uint256 x) internal pure returns (Gia) {
        return Gia.wrap(uint160(x * Q96));
    }

    function nhan(Gia g, uint256 x) internal pure returns (uint256) {
        return (uint256(Gia.unwrap(g)) * x) / Q96;
    }
}

using ThuVienGia for Gia global;

// ---------------------------------------------------------------- 4. unchecked, transient storage, delegatecall
contract SoHoc {
    function congCoKiem(uint8 x, uint8 y) external pure returns (uint8) {
        return x + y; // từ 0.8: tràn số thì hủy giao dịch với Panic(0x11)
    }

    function congKhongKiem(uint8 x, uint8 y) external pure returns (uint8 z) {
        unchecked {
            z = x + y; // quay vòng theo mô-đun 2^8
        }
    }

    function ghiTam(uint256 v) external {
        assembly {
            tstore(0, v)
        }
    }

    function docTam() external view returns (uint256 v) {
        assembly {
            v := tload(0)
        }
    }
}

contract BoDem {
    uint256 public dem; // ô 0
    address public nguoiGoi; // ô 1

    function tang() external {
        dem += 1;
        nguoiGoi = msg.sender;
    }
}

contract UyQuyen {
    uint256 public dem; // cùng bố trí storage với BoDem
    address public nguoiGoi;

    function tangQua(address logic) external {
        // delegatecall: chạy mã của logic trên storage của hợp đồng này, giữ nguyên msg.sender
        bytes memory goi = abi.encodeWithSelector(BoDem.tang.selector);
        (bool ok,) = logic.delegatecall(goi);
        require(ok);
    }
}
