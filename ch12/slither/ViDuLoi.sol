// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

// Hợp đồng ví dụ CÓ LỖI CHỦ Ý cho mục 12.9, để minh họa đầu ra của Slither. KHÔNG dùng vào việc gì khác.
// Một "kho đổi" đơn giản giữ ETH và trả theo yêu cầu, mắc lỗi gọi lại (reentrancy) kinh điển.
contract KhoDoiCoLoi {
    mapping(address => uint256) public soDu;

    function nap() external payable {
        soDu[msg.sender] += msg.value;
    }

    // Lỗi: gọi ra ngoài (chuyển ETH) TRƯỚC khi cập nhật số dư. Kẻ gọi lại rút nhiều lần.
    function rut(uint256 luong) external {
        require(soDu[msg.sender] >= luong, "thieu so du");
        (bool ok,) = msg.sender.call{value: luong}("");
        require(ok, "chuyen that bai");
        soDu[msg.sender] -= luong;
    }
}
