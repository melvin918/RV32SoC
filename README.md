<!-- 在這裡加上：課程名稱、姓名、學號 -->
# RV32IM SoC：5 - stage pipeline RISC-V 處理器與周邊

從 CPU 核心、中斷系統到周邊的完整 SoC，以 SystemVerilog / Verilog 實作，用 Verilator 模擬驗證，可以執行裸機 C 程式與 CoreMark。

## 成果

| 項目 | 結果 |
|---|---|
| 指令集 | RV32IM + Zicsr + Zifencei，M-mode |
| 官方 riscv-tests | `rv32ui` / `rv32um` **49 / 49**、`rv32mi` **14 / 14**（[略過 3 項](#驗證)） |
| CoreMark | **3.10 CoreMark/MHz**，CPI 1.11（[模擬結果](#效能分支預測的效果)） |
| 分支預測 | CoreMark 速度提升 **14.08%** |
| 中斷與例外 | 3 種中斷、9 種同步例外，精確中斷 |
| 周邊 | GPIO、Timer、UART、I2C，全部經由 PLIC 產生中斷 |
| 記憶體階層 | Boot ROM、4 KiB I-Cache、4 KiB D-Cache；記憶體延遲 10 clk 時，CoreMark 快 **9.5 倍**（[比較](#效能快取的效果)） |

## 專題內容

### 期中：分支預測

| 模組 | 功能 | 檔案 | 測試 |
|---|---|---|---|
| **Branch Predictor** | 64 項 BTB + 2-bit BHT；IF 預測、EXE 檢查並訓練 | [`branch_predict.v`](Veri_Src/branch_predict.v) | `make bp` |

成效：CoreMark 的 CPI 由 1.270 降到 1.114，速度提升 **14.08%**（[詳細數據](#效能分支預測的效果)）。

### 期末：中斷控制器、周邊與記憶體階層

**中斷控制器與周邊**

| 模組 | 功能 | 檔案 | 測試 |
|---|---|---|---|
| **PLIC** | 管理 4 個外部中斷：優先權、個別開關、門檻、claim / complete | [`plic.v`](Veri_Src/plic.v) | `make plic` |
| **Timer** | 可除頻的 32-bit 計時器，週期或單次觸發 | [`timer.v`](Veri_Src/timer.v) | `make gptimer` |
| **GPIO** | 8 個腳位，可設方向；上升緣或高電位中斷 | [`gpio.v`](Veri_Src/gpio.v) | `make gpio` |
| **UART** | 8N1 收發，可調 baud rate；偵測 overrun 與 frame error | [`uart.v`](Veri_Src/uart.v) | `make uart` |
| **I2C** | Master，支援重複 START、ACK / NACK、clock stretching | [`i2c.v`](Veri_Src/i2c.v) | `make i2c` |

四個周邊都接到 PLIC，一次中斷的流程如下：

```text
周邊發生事件 → PLIC 選出優先權最高的 → CPU 進入 handler
→ 讀 claim 得知是誰 → 處理並清除周邊的中斷 → 寫 complete → mret 返回
```

**記憶體階層**

| 模組 | 功能 | 檔案 | 測試 |
|---|---|---|---|
| **Boot ROM** | 4 KiB 唯讀開機記憶體；寫入觸發 Store Access Fault；開機程式檢查後跳到 RAM | [`boot_rom.v`](Veri_Src/boot_rom.v) | `make bootrom` |
| **I-Cache** | 4 KiB、16-byte line、Direct-Mapped；命中不多花 clk，補行途中可處理分支修正與中斷 | [`icache.v`](Veri_Src/icache.v) | `make icache` |
| **D-Cache** | 4 KiB、16-byte line、Direct-Mapped、Write-Back + Write-Allocate；MMIO 不快取 | [`dcache.v`](Veri_Src/dcache.v) | `make dcache` |

`fence.i` 會先把 D-Cache 的 dirty line 寫回 RAM，再清除 I-Cache，讓修改過的程式碼正確生效。

成效：記憶體延遲 10 clk 時，CoreMark 的 CPI 由 11.53 降到 1.21（[詳細數據](#效能快取的效果)）。快取是可選的，預設關閉。

## 系統架構

```mermaid
flowchart TB
    subgraph CPU["CPU core"]
        direction LR
        IF --> ID --> EXE --> MEM --> WB
        BP["Branch predictor<br/>BTB + BHT"] -->|predicted PC| IF
        EXE -->|train| BP
        EXE -->|correct PC on mispredict| IF
        MEM <--> TRAP["Trap control<br/>+ CSR"]
    end
    RAM["RAM 2 MiB"]
    BUS{{"Bus"}}
    ROM["Boot ROM 4 KiB"]
    IC["I-Cache 4 KiB<br/>(optional)"]
    DC["D-Cache 4 KiB<br/>(optional)"]
    RAM -->|instructions| IC --> CPU
    ROM -->|instructions| CPU
    CPU <-->|load / store| DC <--> BUS
    BUS <--> ROM
    BUS <--> RAM
    BUS <--> CONSOLE["Console"]
    BUS <--> CLINT
    BUS <--> PLIC
    BUS <--> DEV["GPIO / Timer / UART / I2C"]
    DEV -->|"source 1 ~ 4"| PLIC
    PLIC -->|external interrupt| CPU
    CLINT -->|timer / software interrupt| CPU
```

### 五級管線

| 階段 | 工作 |
|---|---|
| IF | 取指令；同時查 BTB / BHT，猜下一個 PC |
| ID | 解碼、讀暫存器、forwarding、檢查非法指令 |
| EXE | ALU、乘除法、算出分支結果；猜錯就改正 PC 並訓練預測器 |
| MEM | 存取資料；**所有中斷與例外都在這裡決定** |
| WB | 寫回暫存器 |

### 記憶體配置

| 位址 | 裝置 | PLIC source | 檔案 |
|---|---|---|---|
| `0x0000_0000` ~ `0x001F_FFFF` | RAM，2 MiB（程式與資料共用） | – | `dpram.v` |
| `0x0020_0000` ~ `0x002F_FFFF` | Console：`+0x4` 印字、`+0x8` 結束模擬 | – | `console.v` |
| `0x0200_0000` ~ `0x0200_FFFF` | CLINT | – | `clint.v` |
| `0x0C00_0000` ~ `0x0FFF_FFFF` | PLIC | – | `plic.v` |
| `0x1000_0000` ~ `0x1000_0FFF` | GPIO | 1 | `gpio.v` |
| `0x1000_1000` ~ `0x1000_1FFF` | Timer | 2 | `timer.v` |
| `0x1000_2000` ~ `0x1000_2FFF` | UART | 3 | `uart.v` |
| `0x1000_3000` ~ `0x1000_3FFF` | I2C | 4 | `i2c.v` |
| `0x2000_0000` ~ `0x2000_0FFF` | Boot ROM，4 KiB，唯讀（寫入觸發 `mcause = 7`） | – | `boot_rom.v` |

重置後預設從 `0x0000_0000` 開始執行；參數 `REBOOT_ADDR` 可改成從 Boot ROM 開機（`make bootrom`）。C 程式用的位址與位元定義都在 [`test_source/soc_reg.h`](test_source/soc_reg.h)。

## 設計重點

**分支預測**：在 IF 用 64 項 BTB 與 2-bit BHT 預測下一個 PC，在 EXE 檢查「方向」與「目的地」，猜錯才清掉 IF、ID。`fence.i` 需要靠清除管線來重新取指令，所以刻意不讓預測器學習它，避免清除動作被「猜對」而省略。

**快取（可選，預設關閉）**：I-Cache miss 只停住取指；D-Cache miss 凍結整條管線，`minstret` 不會重複計數。D-Cache 只快取 RAM，周邊暫存器一律直接存取。等待途中若發生中斷，還沒完成的 store 不會寫入，返回後重新執行。

任何測試都可以指定記憶體組態，例如：

```bash
make isa ICACHE=1 DCACHE=1 IMEM_LATENCY=10 DMEM_LATENCY=10
```

**精確中斷**：中斷與例外都統一在 MEM 決定：較早的指令全部做完，出錯的指令和後面的指令不留下任何作用。被中斷取消的 load 也不會送出 bus 請求，因此讀取 PLIC claim 這類有副作用的暫存器時，不會遺失中斷。

**冒險處理**：EXE、MEM 的結果直接 forward 到 ID，只有 load-use 需要暫停。CSR 也有 forwarding，而且轉送的是合法化之後的值，和真正寫入 CSR 的結果一致。

**周邊的可靠性**：GPIO、UART、I2C 的外部輸入都先經過兩級同步器。硬體事件與軟體清除在同一個 clk 發生時，以硬體為準，事件不會遺失。

### 中斷與例外

| 種類 | 來源 | `mcause` |
|---|---|---|
| External interrupt | PLIC（GPIO、Timer、UART、I2C） | `0x8000000B` |
| Software interrupt | CLINT `msip` | `0x80000003` |
| Timer interrupt | CLINT `mtime` ≥ `mtimecmp` | `0x80000007` |
| 同步例外 | 指令位址未對齊 / 存取錯誤、非法指令、`ebreak`、load / store 未對齊 / 存取錯誤、`ecall` | 0 ~ 7、11 |

中斷優先權：external > software > timer。`mtvec` 只支援 direct mode。

## 驗證

分成三層，每個周邊都同時有單元測試與 C 程式測試：

| 層級 | 做法 |
|---|---|
| 單元測試 | 用獨立撰寫的模型對照，例如 UART 收發端、I2C 記憶體晶片。UART 有 2167 項檢查，I2C 有 3053 項 |
| 全 SoC 測試 | 組語與 C 程式經由 bus、PLIC 操作真的硬體 |
| 官方測試 | riscv-tests 與 CoreMark 的 CRC 檢查 |

官方測試略過 3 項，因為 CPU 沒有實作對應的功能：

| 測試 | 原因 |
|---|---|
| `ma_data` | 需要硬體處理未對齊存取；本 CPU 會產生例外 |
| `pmpaddr` | 沒有 PMP |
| `breakpoint` | 沒有硬體中斷點（trigger） |

## 效能：分支預測的效果

CoreMark 執行 10 次迭代（GCC 13.2.0，`-O2 -funroll-loops -finline-functions`），CRC 全部正確：

| 指標 | 分支預測 OFF | 分支預測 ON | 變化 |
|---|---|---|---|
| Total Cycles | 3,679,011 | 3,224,961 | −12.34% |
| Total Instructions | 2,895,959 | 2,895,959 | 相同 |
| CPI | 1.270 | 1.114 | −12.34% |
| CoreMark / MHz | 2.718 | **3.101** | **+14.08%** |

OFF 是把 `branch_predict.v` 的 `pred_taken_o` 固定為 0，也就是永遠猜「不跳」，執行同一個 `coremark.bin`。

**解讀時請注意：**

- 這是模擬結果，**不是 EEMBC 官方認可的分數**。官方要求至少執行 10 秒，模擬時用 10 kHz 的名目時脈換算秒數，所以輸出中的 `Total time` 與 `Iterations/Sec` 沒有意義。
- RAM 在同一個 clk 就能讀到資料，乘除法也都只花 1 個 clk。這讓 CPI 很好看，但會限制實際電路的最高時脈。
- 核心檔案來自 [eembc/coremark](https://github.com/eembc/coremark)（commit `96a71e4`），未經修改；只有 `core_portme.c` / `core_portme.h` 是本專案的移植層。

<details>
<summary>CoreMark 完整輸出</summary>

```text
2K performance run parameters for coremark.
CoreMark Size    : 666
Total ticks      : 3224961
Total time (secs): 322
Iterations/Sec   : 0
Iterations       : 10
Compiler version : GCC13.2.0
Compiler flags   : -march=rv32im_zicsr -mabi=ilp32 -O2 -fno-common -funroll-loops -finline-functions
Memory location  : STATIC (on-chip RAM)
seedcrc          : 0xe9f5
[0]crclist       : 0xe714
[0]crcmatrix     : 0x1fd7
[0]crcstate      : 0x8e3a
[0]crcfinal      : 0xfcaf
Correct operation validated. See README.md for run and reporting rules.
---- SoC counters (timed part only) ----
Total ticks          : 3224961
Total retired insts  : 2895959
CPI                  : 1.113
Cycles / Iteration   : 322496
CoreMark / MHz       : 3.100
Note: seconds above use a nominal 10000 Hz clock (simulation);
      this is not an official EEMBC score (10 s run rule).
```

</details>

## 效能：快取的效果

CoreMark 1 次迭代（`make cache_bench`）。「延遲」是模擬較慢的主記憶體：取指與讀寫資料時，RAM 多等的 clk 數。

| 組態 | 延遲 | Total Cycles | CPI | CoreMark / MHz |
|---|---|---|---|---|
| 沒有快取（預設） | 0 | 322,515 | 1.113 | 3.100 |
| I + D Cache | 0 | 331,518 | 1.144 | 3.016 |
| 沒有快取 | 10 | 3,337,718 | 11.525 | 0.299 |
| 只有 I-Cache | 10 | 1,041,152 | 3.595 | 0.960 |
| **I + D Cache** | 10 | **349,754** | **1.207** | **2.859** |

- 延遲 10 時，I + D Cache 比沒有快取快約 **9.5 倍**。
- 延遲 0 時快取反而慢 2.8%，因為 RAM 本來就能當拍回應，快取只多了 miss 的補行時間。
- 這是模擬的延遲模型：沒有快取時，每次存取都要等滿延遲；快取補行時只有第一個 word 要等。

## 限制與未來方向

- **還沒有在 FPGA 上合成或執行**，下一步是量測最高時脈。
- 乘除法目前是單一 clk 的組合電路，RAM 也是同一個 clk 讀出；要提高時脈，需要改成多個 clk。
- 只有 M-mode，沒有 PMP 與虛擬記憶體；`wfi` 當作 `nop` 執行。
- 快取是 Direct-Mapped，miss 時不能處理其他存取；檢查精確 clk 數的測試（`csr`、`clint`、`uart`、`gptimer`）只在預設組態執行。
- UART 沒有 FIFO；I2C 不支援多個 master，也沒有 timeout。

## 快速開始

需要 Verilator 與 `riscv64-unknown-elf-gcc`：

```bash
make hello                     # 執行 C 程式
make uart                      # 測試單一周邊
make coremark ITERATIONS=1     # CoreMark 快速驗證
```

<details>
<summary>完整操作說明：工具版本、riscv-tests、自己的 C 程式、波形</summary>

#### 需要的工具

| 工具 | 開發時使用的版本 |
|---|---|
| Verilator | 5.020 |
| `riscv64-unknown-elf-gcc` | 13.2.0 |
| GTKWave（看波形才需要） | – |

#### 跑第一個程式

```bash
make hello
```

程式的輸出會顯示在畫面上，也會存到 `log/console.log`。

#### 取得 riscv-tests

`make isa` 與 `make isa_mi` 需要官方測試，它不包含在這個 repo 裡：

```bash
git clone https://github.com/riscv/riscv-tests.git
cd riscv-tests
git checkout 1b3f8bd          # 開發時使用的版本
git submodule update --init
cd ..
```

#### 執行自己的 C 程式

把 `my_prog.c` 放進 `test_source/`，然後：

```bash
make crun PROG=my_prog
```

最小範例：

```c
#include "kprintf.h"
#include "util.h"

int main(void)
{
    kprintf("hello %d\n", 123);
    sim_halt();                 /* 結束模擬 */
}
```

- 沒有標準函式庫，印字用 `kprintf`，支援 `%s %c %d %u %x %0Nx %p`。
- 模擬最多 50000 cycle，超過會顯示 `[TIMEOUT]`。

#### 看波形

除了 CoreMark，每次模擬都會產生 `wave.vcd`，用 `make wave` 開啟。

</details>

<details>
<summary>所有測試指令</summary>

| 指令 | 內容 |
|---|---|
| `make isa` | 官方 `rv32ui` + `rv32um`；`make isa T="add mul"` 只跑指定項目 |
| `make isa_mi` | 官方 `rv32mi`（trap 與 CSR） |
| `make csr` | CSR 指令與冒險 |
| `make trap` | 中斷、例外、優先權 |
| `make clint` / `make plic` | 中斷控制器 |
| `make bp` | 分支預測 |
| `make gpio` / `make gptimer` / `make uart` / `make i2c` | 周邊：單元測試 + C 程式 |
| `make bootrom` | Boot ROM：單元測試 + 從 ROM 開機、防寫、跳到 RAM |
| `make icache` / `make dcache` | 快取：單元測試 + 全 SoC 測試 |
| `make cache_bench` | CoreMark 在 5 種快取 / 延遲組態下的比較 |
| `make hello` / `make ctest` | C 執行環境與 console |
| `make timer` | 用 CLINT 做計時器中斷的 C 示範（不是 `timer.v` 的測試） |
| `make coremark` | CoreMark 跑分 |

</details>

<details>
<summary>周邊暫存器</summary>

| Offset | GPIO | Timer | UART | I2C |
|---|---|---|---|---|
| `0x00` | DIR | CTRL | DATA | DATA |
| `0x04` | OUT | PRESCALE | STATUS | CMD |
| `0x08` | IN | PERIOD | IE | STATUS |
| `0x0C` | IE | COUNT | DIV | IE |
| `0x10` | IP | IP | – | DIV |
| `0x14` | TYPE | – | – | – |

- **GPIO**：8 個腳位，可設方向；每個腳位可選上升緣或高電位中斷。
- **Timer**：每 `(PRESCALE + 1) × (PERIOD + 1)` 個 clk 觸發一次，可設週期或單次。
- **UART**：8N1，每個 bit 為 `DIV + 1` 個 clk；可偵測 overrun 與 frame error。
- **I2C**：單一 master，1/4 個 bit 為 `DIV + 1` 個 clk（`DIV` 至少 3）；支援重複 START 與 clock stretching。

> 「寫 1 清除」的暫存器（GPIO / Timer 的 IP、UART / I2C 的 STATUS）請用 32-bit 寫入，不要用 `sb` / `sh`。

</details>

<details>
<summary>目錄結構</summary>

```text
Veri_Src/          RTL
  soc_top.v          頂層：CPU + bus + 記憶體 + 周邊
  core_top.v         CPU 頂層
  if_*, id*, exe*, mem*   管線各階段與管線暫存器
  branch_predict.v   BTB + BHT
  boot_rom.v         Boot ROM
  icache.v, dcache.v I-Cache、D-Cache
  mem_delay.v        模擬較慢的主記憶體
  pipe_ctrl.v        stall / flush
  interrupt_ctrl.v   決定要不要進入 trap中斷
  csr.v              CSR
test_source/       測試與 C 執行環境
  tb.cpp             模擬主程式，也模擬板子（GPIO 接線、UART 回接、I2C 記憶體）
  tb_*.v             單元測試
  *_test.S, *_test.c 全 SoC 測試
  boot.S, link.ld, kprintf.c, util.c   C 執行環境
coremark/          CoreMark 與移植層
isa_env/           riscv-tests 的執行環境
run_isa.sh, run_isa_mi.sh   官方測試腳本
```

</details>

## 授權

`coremark/` 內的官方原始碼採 Apache License 2.0。CoreMark® 是 EEMBC 的註冊商標，使用規則見 [`coremark/LICENSE.md`](coremark/LICENSE.md)。
