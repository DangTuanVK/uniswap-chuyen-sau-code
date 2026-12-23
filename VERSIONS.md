# Phiên bản mã nguồn dùng trong sách

Mốc của sách: **các bản đã triển khai**. Chốt ngày 2026-12-18. Không `git pull` trong thư mục này.

| Repo | Nhánh/thẻ | Commit | Ngày commit | Căn cứ chọn |
|---|---|---|---|---|
| v2-core | thẻ v1.0.1 | `4dd59067c76dea4a0e8e4bfdda41877a6b16dedc` | 2020-05-18 | Thẻ phát hành cuối; phần `contracts/` không đổi từ v1.0.0 tới đầu nhánh chính. |
| v2-periphery | commit (không có thẻ) | `dda62473e2da448bc9cb8f4514dadda4aeede5f4` | 2020-12-22 | Commit cuối cùng sửa `contracts/`; `UniswapV2Router02.sol` không đổi từ 05/06/2020. |
| v3-core | thẻ v1.0.0 | `e3589b192d0be27e100cd0daaf6c97204fdb1899` | 2021-05-04 | Thẻ phát hành ngày 04/05/2021; `contracts/` từ đó tới đầu nhánh chính chỉ đổi giấy phép, pragma của `FullMath`, chú thích và định dạng. |
| v3-periphery | thẻ v1.0.0 | `464a8a49611272f7349c970e0fadb7ec1d3c1086` | 2021-05-04 | Thẻ phát hành cùng ngày với v3-core v1.0.0. |
| v4-core | thẻ v4.0.0 | `e50237c43811bd9b526eff40f26772152a42daba` | 2025-01-21 | Thẻ phát hành duy nhất của kho. |
| v4-periphery | commit (không có thẻ) | `4d85e047e321d0c02134fec9044879c0cd00ea7d` | 2025-01-20 | Commit mà universal-router `b122a8d` ghim ở `lib/v4-periphery`. |
| universal-router | commit (không có thẻ) | `b122a8d2a5d5cdd616252e62cc5c112cb99b432d` | 2025-02-11 | Commit ghi địa chỉ `UniversalRouterV2` của mainnet vào `deploy-addresses/mainnet.json`; `contracts/` không đổi từ 03/12/2024. |
| solidity-lib | commit (không có thẻ) | `c01640b0f0f1d8a85cba8de378cc48469fcfd9a6` | 2020-12-16 | Gói `@uniswap/lib` 4.0.1-alpha mà v2-periphery khai báo; chỉ dùng `TransferHelper.sol` |
| openzeppelin-contracts-0.7 | `v3.4.1-solc-0.7-2` | `1c3d6c97f7469721b9c683706c88558d544fc0da` | 2021-03-03 | Phụ thuộc của v3-periphery (`@openzeppelin/contracts` 3.4.1 cho Solidity 0.7); chỉ để biên dịch `SwapRouter` trong ví dụ từ chương 4, sách không trích mã từ kho này |
| permit2 | thẻ 0x000000000022D473030F116dDEE9F6B43aC78BA3 | `cc306b601f172c51bc04334a109e98340456620b` | 2022-11-17 | Thẻ đặt theo địa chỉ triển khai của Permit2. |
| UniswapX | thẻ v2.1.0 | `df1dbfe2439c3c648ab5e3089953780ab7fc40b7` | 2024-08-05 | Giả định mặc định khi viết chương 11 (18/12/2026): `v2.1.0` chỉ thêm lệnh ưu tiên so với `v2.0.0`, bản mà README ghi là đã triển khai reactor Dutch V2. |

## Mức độ kiểm chứng

Các commit trên được chọn từ bằng chứng **trong git**: thẻ phát hành, tệp địa chỉ triển khai và commit mà kho khác ghim làm submodule. Chưa đối chiếu bytecode trên chuỗi với bản biên dịch từ các commit này.

- `v4-core`: universal-router `b122a8d` ghim v4-periphery `4d85e047`, và commit đó ghim v4-core `b619b671` (08/11/2024). `b619b671` khác thẻ `v4.0.0` ở 5 tệp trong `src` (10 dòng thêm, 3 dòng bớt). Sách dùng thẻ `v4.0.0`.
- `permit2`: submodule `lib/solmate` được khởi tạo ở commit `8d910d87` (commit mà permit2 ghim) vì `Permit2.sol` nhập `solmate/...`; lệnh: `git -C permit2 submodule update --init lib/solmate`. Commit v4-periphery `4d85e047` ghim `lib/permit2` ở `cc56ad0f`, khác commit của sách (`cc306b60`); chưa so hai bản.
- `universal-router`: hai submodule của kho được khởi tạo ở đúng commit mà kho ghim, để biên dịch router trong dự án của sách: `lib/v3-periphery` (`b325bb09`, 05/07/2022, nhánh dùng Solidity 0.8) và `lib/permit2` (`cc56ad0f`, 29/09/2023, có `IPermit2.sol`). Lệnh: `git -C universal-router submodule update --init lib/v3-periphery lib/permit2`. Hợp đồng Permit2 mà các phép thử triển khai vẫn là bản `cc306b60`.
- `universal-router`: mainnet có nhiều bản (`UniversalRouterV2`, `V2_1_1`, `V2_1_2`). Sách dùng bản `UniversalRouterV2`, bản đầu tiên hỗ trợ v4. Thẻ `2.0.0` của kho trỏ tới một commit muộn hơn (29/04/2025) nên không dùng.
- `UniswapX`: submodule `lib/openzeppelin-contracts` được khởi tạo ở commit kho ghim (`e50c24f5`, tải nông) để biên dịch các reactor: `git -C UniswapX submodule update --init --depth 1 lib/openzeppelin-contracts`.
- `UniswapX`: `deployments.md` ở đầu nhánh chính ghi `V3DutchOrderReactor` triển khai ngày 07/05/2026, nhưng thẻ `v2.1.0` chưa có tệp reactor đó. Cần chốt lại trước khi viết chương 11.
- Tính năng có ở đầu nhánh chính nhưng **không** có ở mốc này (chỉ vào chương 13): permissioned pools, margin trading, `ReservesLens`, Universal Router 2.3.0.

## Mã trước khi sửa (chương 12)

Hai git worktree chứa mã ở commit ngay trước bản vá, cho phần tái hiện phát hiện của chương 12:

| Worktree | Commit | Là gì |
|---|---|---|
| `v3-core-tob005` | `e401f66a318199bca9c27e94af6fcf3084e9f7c9` | v3-core ở một commit còn lỗi TOB-UNI-005, 8 commit trước commit sửa `a4fb75c` ("fix swap underpayment bug", 01/03/2021) |
| `UniswapX-v1.0.0` | `597cf617dd6d32b3f181edbc37aed11bc5648d93` | UniswapX thẻ v1.0.0 (bản có lỗi thanh toán, đã ngừng dùng) |

Dựng lại:

```bash
git -C v3-core worktree add --detach ../v3-core-tob005 e401f66a318199bca9c27e94af6fcf3084e9f7c9
git -C UniswapX worktree add --detach ../UniswapX-v1.0.0 v1.0.0
```

## Dựng lại

```bash
mkdir code-uniswap && cd code-uniswap
git clone https://github.com/Uniswap/v2-core.git && git -C v2-core checkout 4dd59067c76dea4a0e8e4bfdda41877a6b16dedc
git clone https://github.com/Uniswap/v2-periphery.git && git -C v2-periphery checkout dda62473e2da448bc9cb8f4514dadda4aeede5f4
git clone https://github.com/Uniswap/v3-core.git && git -C v3-core checkout e3589b192d0be27e100cd0daaf6c97204fdb1899
git clone https://github.com/Uniswap/v3-periphery.git && git -C v3-periphery checkout 464a8a49611272f7349c970e0fadb7ec1d3c1086
git clone https://github.com/Uniswap/v4-core.git && git -C v4-core checkout e50237c43811bd9b526eff40f26772152a42daba
git clone https://github.com/Uniswap/v4-periphery.git && git -C v4-periphery checkout 4d85e047e321d0c02134fec9044879c0cd00ea7d
git clone https://github.com/Uniswap/universal-router.git && git -C universal-router checkout b122a8d2a5d5cdd616252e62cc5c112cb99b432d
git clone https://github.com/Uniswap/solidity-lib.git && git -C solidity-lib checkout c01640b0f0f1d8a85cba8de378cc48469fcfd9a6
git clone --depth 1 --branch v3.4.1-solc-0.7-2 https://github.com/OpenZeppelin/openzeppelin-contracts.git openzeppelin-contracts-0.7
git clone https://github.com/Uniswap/permit2.git && git -C permit2 checkout cc306b601f172c51bc04334a109e98340456620b
git clone https://github.com/Uniswap/UniswapX.git && git -C UniswapX checkout df1dbfe2439c3c648ab5e3089953780ab7fc40b7
# chỉ cần khi biên dịch và chạy test của từng kho:
git -C v4-core submodule update --init --recursive
```

## Tài liệu đặc tả

Ba whitepaper nằm ở `refs/pdf/`, bản văn bản ở `refs/txt/`; xem `refs/MANIFEST.md`.
