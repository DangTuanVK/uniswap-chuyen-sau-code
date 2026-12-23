pragma solidity =0.6.6;

import "v2-periphery/libraries/UniswapV2OracleLibrary.sol";
import "v2-periphery/libraries/UniswapV2LiquidityMathLibrary.sol";

// Lớp vỏ gọi thẳng hai thư viện của v2-periphery mà router không dùng, để phép thử viết bằng Solidity 0.8
// gọi được các hàm internal của chúng. Không có logic riêng.
contract NgoaiViThu {
    function giaTichLuyHienTai(address pair) external view returns (uint256 p0, uint256 p1, uint32 t) {
        return UniswapV2OracleLibrary.currentCumulativePrices(pair);
    }

    function lenhChenhLech(uint256 giaA, uint256 giaB, uint256 duTruA, uint256 duTruB)
        external
        pure
        returns (bool aSangB, uint256 luongVao)
    {
        return UniswapV2LiquidityMathLibrary.computeProfitMaximizingTrade(giaA, giaB, duTruA, duTruB);
    }

    function duTruSauChenhLech(address nhaMay, address a, address b, uint256 giaA, uint256 giaB)
        external
        view
        returns (uint256, uint256)
    {
        return UniswapV2LiquidityMathLibrary.getReservesAfterArbitrage(nhaMay, a, b, giaA, giaB);
    }

    function giaTriThanhKhoan(address nhaMay, address a, address b, uint256 coPhan) external view returns (uint256, uint256) {
        return UniswapV2LiquidityMathLibrary.getLiquidityValue(nhaMay, a, b, coPhan);
    }
}
