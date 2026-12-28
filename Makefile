# ==========================================
# 工具鏈與參數設定
# ==========================================
# 請確認你的 RISC-V GCC 名稱，若為 32 位元版本請將 64 改為 32
RV_GCC     = riscv64-unknown-elf-gcc
RV_OBJCOPY = riscv64-unknown-elf-objcopy
VERILATOR  = verilator

# 指定編譯架構為 RV32IM (務必加上 M 才能支援乘除法指令)
RV_ARCH    = -march=rv32im -mabi=ilp32 -nostdlib -nostartfiles -Ttext=0x0

# ==========================================
# 路徑與檔案定義
# ==========================================
V_SRC_DIR  = ./Veri_Src
TEST_DIR   = ./test_source

# 頂層模組：soc_top.v（內含 core_top + bus + dpram）
TOP_MODULE = soc_top
V_TOP      = $(V_SRC_DIR)/$(TOP_MODULE).v

# C++ Testbench 檔案
TB_CPP     = $(TEST_DIR)/tb.cpp $(TEST_DIR)/sim_mem.cpp

# 組合語言測試檔
TEST_S     = $(TEST_DIR)/test.S
TEST_ELF   = $(TEST_DIR)/test.elf
TEST_BIN   = $(TEST_DIR)/test.bin

# 記憶體組態，任何測試都可以加，例如：make isa ICACHE=1 DCACHE=1 IMEM_LATENCY=10 DMEM_LATENCY=10
#   ICACHE / DCACHE = 1：使用 4 KiB I-Cache / D-Cache
#   IMEM_LATENCY / DMEM_LATENCY = n：RAM 取指 / 讀寫資料多等 n 個 clk
# 預設（全部 0）時序和沒有快取時相同；其他組態各有自己的編譯目錄
ICACHE       ?= 0
DCACHE       ?= 0
IMEM_LATENCY ?= 0
DMEM_LATENCY ?= 0
ifeq ($(ICACHE)$(DCACHE)$(IMEM_LATENCY)$(DMEM_LATENCY),0000)
SIM_DIR = obj_dir
else
SIM_DIR = obj_dir_ic$(ICACHE)_dc$(DCACHE)_lat$(IMEM_LATENCY)_$(DMEM_LATENCY)
endif
SIM_CFG = -GICACHE_EN=$(ICACHE) -GDCACHE_EN=$(DCACHE) -GIMEM_LATENCY=$(IMEM_LATENCY) -GDMEM_LATENCY=$(DMEM_LATENCY)
export ICACHE DCACHE IMEM_LATENCY DMEM_LATENCY
export SIM = ./$(SIM_DIR)/V$(TOP_MODULE)

# ==========================================
# 執行規則 (Target Rules)
# ==========================================
.PHONY: all build_rv build_sim run wave clean isa ctest hello crun csr clint trap plic isa_mi timer bp gpio gptimer uart i2c coremark bootrom icache dcache cache_bench

# 預設輸入 make 時，同時編譯組語與 Verilog 硬體
all: build_rv build_sim

# 1. 編譯 RISC-V 組合語言 (test.S -> test.elf -> test.bin)
build_rv: $(TEST_S)
	$(RV_GCC) $(RV_ARCH) -o $(TEST_ELF) $(TEST_S)
	$(RV_OBJCOPY) -O binary $(TEST_ELF) $(TEST_BIN)

# 2. 呼叫 Verilator 將 Verilog 轉成 C++ 模型，並與 tb.cpp 編譯出執行檔
build_sim:
	$(VERILATOR) -Wno-fatal -I$(V_SRC_DIR) --cc --top-module $(TOP_MODULE) $(V_TOP) --exe $(TB_CPP) --trace --build \
		$(SIM_CFG) -Mdir $(SIM_DIR)

# 3. 執行模擬 (對應你之前的 make run)
run:
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(TEST_BIN)

# 4. 開啟波形圖 (對應你之前的 make wave)
wave:
	gtkwave wave.vcd &

# 5. 執行 riscv-tests ISA 測試 (rv32ui + rv32um)
#    make isa              -> 全部
#    make isa T="add mul"  -> 只跑指定的測試
isa: build_sim
	./run_isa.sh $(T)

#    make isa_mi               -> 官方 rv32mi（M-mode trap / CSR）
#    make isa_mi T="illegal"   -> 只跑指定的測試
isa_mi: build_sim
	@mkdir -p log
	./run_isa_mi.sh $(T)

# 7. console 測試：console MMIO 印字 + halt，並檢查 bus 回應選擇
#    預期：印出 A、x11 = 12345678、x12 = 12340a78、[HALT]
CTEST_S   = $(TEST_DIR)/console_test.S
CTEST_ELF = $(TEST_DIR)/console_test.elf
CTEST_BIN = $(TEST_DIR)/console_test.bin

ctest: build_sim
	$(RV_GCC) $(RV_ARCH) -o $(CTEST_ELF) $(CTEST_S)
	$(RV_OBJCOPY) -O binary $(CTEST_ELF) $(CTEST_BIN)
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(CTEST_BIN)
	@echo "---- log/console.log ----"
	@cat log/console.log

# 9. CSR 測試 (Zicsr)
#    (1) 單元測試 tb_exe_system_type.v：直接檢查 csr_we（rs1=x0 / uimm=0 不寫）
#        單元測試 tb_csr.v：trap 進入/返回、mip、固定位元、WB bypass
#        單元測試 tb_sys_pipe.v：ecall/mret 解碼，PC 與旗標傳到 MEM
#    (2) 全 SoC 測試 csr_test.S：6 條指令功能 + MEM->EXE / WB->EXE 冒險 + 唯讀 CSR
#    預期：全部印出 [PASS]
CSR_ARCH     = -march=rv32im_zicsr -mabi=ilp32 -nostdlib -nostartfiles -Ttext=0x0
CSRTEST_S    = $(TEST_DIR)/csr_test.S
CSRTEST_ELF  = $(TEST_DIR)/csr_test.elf
CSRTEST_BIN  = $(TEST_DIR)/csr_test.bin
CSR_UNIT_DIR = obj_dir_csr_unit
CSR_UNIT_TBS = tb_exe_system_type tb_csr tb_sys_pipe

csr: build_sim
	@mkdir -p $(CSR_UNIT_DIR)
	@for tb in $(CSR_UNIT_TBS); do \
		rm -f $(CSR_UNIT_DIR)/$$tb/V$$tb; \
		$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module $$tb \
			$(TEST_DIR)/$$tb.v -Mdir $(CSR_UNIT_DIR)/$$tb > /dev/null & \
	done; wait
	@for tb in $(CSR_UNIT_TBS); do \
		./$(CSR_UNIT_DIR)/$$tb/V$$tb > $(CSR_UNIT_DIR)/$$tb.log || exit 1; \
		cat $(CSR_UNIT_DIR)/$$tb.log; \
		grep -q "^\[PASS\]" $(CSR_UNIT_DIR)/$$tb.log || exit 1; \
	done
	$(RV_GCC) $(CSR_ARCH) -o $(CSRTEST_ELF) $(CSRTEST_S)
	$(RV_OBJCOPY) -O binary $(CSRTEST_ELF) $(CSRTEST_BIN)
	$(RV_OBJDUMP) -d $(CSRTEST_ELF) > $(TEST_DIR)/csr_test.dump
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(CSRTEST_BIN)

# 10. CLINT 測試
#    (1) 單元測試 tb_clint.v：暫存器讀寫、mtime 遞增、中斷線
#    (2) 全 SoC 測試 clint_test.S：經由 bus 讀寫 CLINT
#    預期：兩個都印出 [PASS]
CLINTTEST_S    = $(TEST_DIR)/clint_test.S
CLINTTEST_ELF  = $(TEST_DIR)/clint_test.elf
CLINTTEST_BIN  = $(TEST_DIR)/clint_test.bin
CLINT_UNIT_DIR = obj_dir_clint_unit

clint: build_sim
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_clint \
		$(TEST_DIR)/tb_clint.v $(V_SRC_DIR)/clint.v -Mdir $(CLINT_UNIT_DIR) > /dev/null
	./$(CLINT_UNIT_DIR)/Vtb_clint | tee $(CLINT_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(CLINT_UNIT_DIR)/result.log
	$(RV_GCC) $(RV_ARCH) -o $(CLINTTEST_ELF) $(CLINTTEST_S)
	$(RV_OBJCOPY) -O binary $(CLINTTEST_ELF) $(CLINTTEST_BIN)
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(CLINTTEST_BIN)

# 11. Trap 測試
#    trap_test.S   ：ecall / mret、software / timer 中斷、優先權、精確中斷
#    except_test.S ：所有例外的 mcause / mepc / mtval，以及出錯指令沒有副作用
#    預期：兩個都印出 [PASS]
TRAP_PROGS = trap_test except_test

trap: build_sim
	@mkdir -p log
	@for p in $(TRAP_PROGS); do \
		$(RV_GCC) $(CSR_ARCH) -o $(TEST_DIR)/$$p.elf $(TEST_DIR)/$$p.S || exit 1; \
		$(RV_OBJCOPY) -O binary $(TEST_DIR)/$$p.elf $(TEST_DIR)/$$p.bin || exit 1; \
		$(RV_OBJDUMP) -d $(TEST_DIR)/$$p.elf > $(TEST_DIR)/$$p.dump; \
		echo "---- $$p ----"; \
		./$(SIM_DIR)/V$(TOP_MODULE) $(TEST_DIR)/$$p.bin || exit 1; \
	done

# 12. PLIC / 外部中斷測試
#    (1) 單元測試 tb_plic.v
#    (2) 全 SoC 測試 plic_test.S（--ext-irq：tb.cpp 用 x25 的 bit 1 驅動 GPIO 腳位 0）
#    預期：兩個都印出 [PASS]
PLIC_UNIT_DIR = obj_dir_plic_unit

plic: build_sim
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_plic \
		$(TEST_DIR)/tb_plic.v -Mdir $(PLIC_UNIT_DIR) > /dev/null
	./$(PLIC_UNIT_DIR)/Vtb_plic | tee $(PLIC_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(PLIC_UNIT_DIR)/result.log
	$(RV_GCC) $(CSR_ARCH) -o $(TEST_DIR)/plic_test.elf $(TEST_DIR)/plic_test.S
	$(RV_OBJCOPY) -O binary $(TEST_DIR)/plic_test.elf $(TEST_DIR)/plic_test.bin
	$(RV_OBJDUMP) -d $(TEST_DIR)/plic_test.elf > $(TEST_DIR)/plic_test.dump
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(TEST_DIR)/plic_test.bin --ext-irq

# 8. 裸機 C 程式：boot.S + util.c + kprintf.c + <PROG>.c，用 link.ld 連結
#    make hello                 -> 編譯並模擬 helloworld.c
#    make crun PROG=boot_test   -> 編譯並模擬其他 C 程式
#    產物：test_source/<PROG>.elf / .bin / .dump（反組譯）
PROG      ?= helloworld
C_ARCH     = -march=rv32im_zicsr -mabi=ilp32 -nostdlib -nostartfiles
C_FLAGS    = $(C_ARCH) -ffreestanding -O2 -Wall -Wextra \
             -T $(TEST_DIR)/link.ld -Wl,--no-warn-rwx-segments
C_RT_SRCS  = $(TEST_DIR)/boot.S $(TEST_DIR)/util.c $(TEST_DIR)/kprintf.c
C_HDRS     = $(TEST_DIR)/soc_reg.h $(TEST_DIR)/util.h $(TEST_DIR)/kprintf.h $(TEST_DIR)/csr.h $(TEST_DIR)/link.ld
RV_OBJDUMP = riscv64-unknown-elf-objdump

$(TEST_DIR)/%.elf: $(TEST_DIR)/%.c $(C_RT_SRCS) $(C_HDRS)
	$(RV_GCC) $(C_FLAGS) -o $@ $(C_RT_SRCS) $<
	$(RV_OBJDUMP) -d $@ > $(TEST_DIR)/$*.dump

$(TEST_DIR)/%.bin: $(TEST_DIR)/%.elf
	$(RV_OBJCOPY) -O binary $< $@

crun: build_sim $(TEST_DIR)/$(PROG).bin
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(TEST_DIR)/$(PROG).bin --halt-only
	@echo "---- log/console.log ----"
	@cat log/console.log

.PRECIOUS: $(TEST_DIR)/%.elf

hello:
	$(MAKE) crun PROG=helloworld

# 13. C 語言計時器中斷示範 timer_demo.c
#    預期：5 行 [tick N]，最後印出 PASS
timer:
	$(MAKE) crun PROG=timer_demo
	@grep -q "^PASS" log/console.log

# 14. 分支預測測試
#    (1) 單元測試 tb_branch_predict.v：查表、2-bit 計數器、替換、隨機比對
#    (2) 全 SoC 測試 bp_test.S：迴圈變快、jalr 目的地改變、fence.i、trap、minstret
#    預期：兩個都印出 [PASS]
BP_UNIT_DIR = obj_dir_bp_unit
BP_ARCH     = -march=rv32im_zicsr_zifencei -mabi=ilp32 -nostdlib -nostartfiles -Ttext=0x0

bp: build_sim
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_branch_predict \
		$(TEST_DIR)/tb_branch_predict.v -Mdir $(BP_UNIT_DIR) > /dev/null
	./$(BP_UNIT_DIR)/Vtb_branch_predict | tee $(BP_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(BP_UNIT_DIR)/result.log
	$(RV_GCC) $(BP_ARCH) -o $(TEST_DIR)/bp_test.elf $(TEST_DIR)/bp_test.S
	$(RV_OBJCOPY) -O binary $(TEST_DIR)/bp_test.elf $(TEST_DIR)/bp_test.bin
	$(RV_OBJDUMP) -d $(TEST_DIR)/bp_test.elf > $(TEST_DIR)/bp_test.dump
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(TEST_DIR)/bp_test.bin

# 15. GPIO 測試
#    (1) 單元測試 tb_gpio.v：暫存器、同步器、上升緣 / 高電位、寫 1 清除
#    (2) C 程式 gpio_test.c：經由 bus 與 PLIC（tb.cpp 把腳位 0~3 接到 4~7）
#    預期：兩個都印出 PASS
GPIO_UNIT_DIR = obj_dir_gpio_unit

gpio: build_sim
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_gpio \
		$(TEST_DIR)/tb_gpio.v -Mdir $(GPIO_UNIT_DIR) > /dev/null
	./$(GPIO_UNIT_DIR)/Vtb_gpio | tee $(GPIO_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(GPIO_UNIT_DIR)/result.log
	$(MAKE) crun PROG=gpio_test
	@grep -q "^PASS" log/console.log

# 16. 通用計時器 timer.v 測試（make timer 是 CLINT 的示範，不是這個）
#    (1) 單元測試 tb_timer.v：除頻、週期、單次模式、暫停、寫 1 清除
#    (2) C 程式 gptimer_test.c：經由 bus 與 PLIC，並和 GPIO 共用一個 handler
#    預期：兩個都印出 PASS
GPTIMER_UNIT_DIR = obj_dir_gptimer_unit

gptimer: build_sim
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_timer \
		$(TEST_DIR)/tb_timer.v -Mdir $(GPTIMER_UNIT_DIR) > /dev/null
	./$(GPTIMER_UNIT_DIR)/Vtb_timer | tee $(GPTIMER_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(GPTIMER_UNIT_DIR)/result.log
	$(MAKE) crun PROG=gptimer_test
	@grep -q "^PASS" log/console.log

# 17. UART 測試
#    (1) 單元測試 tb_uart.v：獨立的收發模型，檢查位元長度、overrun、frame error、速度誤差
#    (2) C 程式 uart_test.c：經由 bus 與 PLIC 中斷收發（tb.cpp 把 tx 接回 rx）
#    預期：兩個都印出 PASS
UART_UNIT_DIR = obj_dir_uart_unit

uart: build_sim
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_uart \
		$(TEST_DIR)/tb_uart.v -Mdir $(UART_UNIT_DIR) > /dev/null
	./$(UART_UNIT_DIR)/Vtb_uart | tee $(UART_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(UART_UNIT_DIR)/result.log
	$(MAKE) crun PROG=uart_test
	@grep -q "^PASS" log/console.log

# 18. I2C 測試
#    (1) 單元測試 tb_i2c.v：獨立的 slave 模型，檢查時序、ACK/NACK、重複 START、clock stretching
#    (2) C 程式 i2c_test.c：讀寫 tb.cpp 模擬的記憶體晶片（位址 0x50），輪詢與中斷
#    預期：兩個都印出 PASS
I2C_UNIT_DIR = obj_dir_i2c_unit

i2c: build_sim
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_i2c \
		$(TEST_DIR)/tb_i2c.v -Mdir $(I2C_UNIT_DIR) > /dev/null
	./$(I2C_UNIT_DIR)/Vtb_i2c | tee $(I2C_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(I2C_UNIT_DIR)/result.log
	$(MAKE) crun PROG=i2c_test
	@grep -q "^PASS" log/console.log

# 19. CoreMark 跑分（裸機，2K performance run）
#    make coremark                  -> 10 次迭代
#    make coremark ITERATIONS=1     -> 快速驗證
#    預期：5 組 CRC、Correct operation validated，最後是 CPI 與 CoreMark/MHz
ITERATIONS   ?= 10
CM_MAX_CYCLE ?= 200000000
CM_DIR        = ./coremark
CM_SRCS       = $(addprefix $(CM_DIR)/, core_list_join.c core_main.c core_matrix.c core_state.c core_util.c core_portme.c)
CM_FLAGS      = -march=rv32im_zicsr -mabi=ilp32 -O2 -fno-common -funroll-loops -finline-functions
CM_LINK       = -nostdlib -nostartfiles -ffreestanding -T $(TEST_DIR)/link.ld -Wl,--no-warn-rwx-segments

coremark: build_sim
	$(RV_GCC) $(CM_FLAGS) $(CM_LINK) -I$(CM_DIR) -I$(TEST_DIR) \
		-DITERATIONS=$(ITERATIONS) -DPERFORMANCE_RUN=1 -DFLAGS_STR='"$(CM_FLAGS)"' \
		-o $(CM_DIR)/coremark.elf $(C_RT_SRCS) $(CM_SRCS) -lgcc
	$(RV_OBJDUMP) -d $(CM_DIR)/coremark.elf > $(CM_DIR)/coremark.dump
	$(RV_OBJCOPY) -O binary $(CM_DIR)/coremark.elf $(CM_DIR)/coremark.bin
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(CM_DIR)/coremark.bin --halt-only --no-trace --max-cycles=$(CM_MAX_CYCLE)
	@grep -q "^Correct operation validated" log/console.log

# 20. Boot ROM 測試
#    (1) 單元測試 tb_boot_rom.v：兩個讀取埠、位址轉換、寫入報錯
#    (2) 從 Boot ROM 開機（PC = 0x2000_0000）：bootrom.c 印訊息、測 UART、測防寫，
#        再跳到 RAM 執行 helloworld.c。另外編譯一份模擬器，不影響其他測試的 obj_dir
#    預期：[PASS]、[boot] 訊息、最後是 helloworld 的 PASS
BOOT_UNIT_DIR = obj_dir_bootrom_unit
BOOT_SIM_DIR  = $(SIM_DIR)_bootrom
BOOT_ARCH     = -march=rv32im_zicsr_zifencei -mabi=ilp32 -nostdlib -nostartfiles -ffreestanding
BOOT_SRCS     = $(TEST_DIR)/bootrom_start.S $(TEST_DIR)/bootrom.c $(TEST_DIR)/kprintf.c

$(TEST_DIR)/bootrom.hex: $(BOOT_SRCS) $(TEST_DIR)/bootrom.ld $(C_HDRS)
	$(RV_GCC) $(BOOT_ARCH) -Os -Wall -Wextra -T $(TEST_DIR)/bootrom.ld -Wl,--no-warn-rwx-segments \
		-o $(TEST_DIR)/bootrom.elf $(BOOT_SRCS)
	$(RV_OBJDUMP) -d $(TEST_DIR)/bootrom.elf > $(TEST_DIR)/bootrom.dump
	$(RV_OBJCOPY) -O binary $(TEST_DIR)/bootrom.elf $(TEST_DIR)/bootrom.bin
	od -An -v -tx4 -w4 $(TEST_DIR)/bootrom.bin | tr -d ' ' > $@

bootrom: $(TEST_DIR)/bootrom.hex $(TEST_DIR)/helloworld.bin
	@mkdir -p $(BOOT_UNIT_DIR) log
	awk 'BEGIN { for (i = 0; i < 1000; i++) printf "a%07x\n", (i * 98765) % 268435456 }' > $(BOOT_UNIT_DIR)/pattern.hex
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_boot_rom \
		$(TEST_DIR)/tb_boot_rom.v -Mdir $(BOOT_UNIT_DIR) > /dev/null
	./$(BOOT_UNIT_DIR)/Vtb_boot_rom | tee $(BOOT_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(BOOT_UNIT_DIR)/result.log
	$(VERILATOR) -Wno-fatal -I$(V_SRC_DIR) --cc --top-module $(TOP_MODULE) $(V_TOP) --exe $(TB_CPP) --trace --build \
		-GREBOOT_ADDR=536870912 -GBootFile='"$(TEST_DIR)/bootrom.hex"' -Mdir $(BOOT_SIM_DIR) $(SIM_CFG)
	./$(BOOT_SIM_DIR)/V$(TOP_MODULE) $(TEST_DIR)/helloworld.bin --halt-only
	@grep -q "^\[boot\] jump to RAM" log/console.log
	@grep -q "^PASS" log/console.log

# 21. I-Cache 測試
#    (1) 單元測試 tb_icache.v：命中、補行、換行、補行途中換 PC 或 fence.i，隨機比對
#    (2) 全 SoC 測試 icache_test.S（ICACHE=1、IMEM_LATENCY=10）
#    預期：兩個都印出 [PASS]
ICACHE_UNIT_DIR = obj_dir_icache_unit

icache:
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_icache \
		$(TEST_DIR)/tb_icache.v -Mdir $(ICACHE_UNIT_DIR) > /dev/null
	./$(ICACHE_UNIT_DIR)/Vtb_icache | tee $(ICACHE_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(ICACHE_UNIT_DIR)/result.log
	$(MAKE) icache_soc ICACHE=1 IMEM_LATENCY=10

.PHONY: icache_soc
icache_soc: build_sim
	$(RV_GCC) $(BP_ARCH) -o $(TEST_DIR)/icache_test.elf $(TEST_DIR)/icache_test.S
	$(RV_OBJCOPY) -O binary $(TEST_DIR)/icache_test.elf $(TEST_DIR)/icache_test.bin
	$(RV_OBJDUMP) -d $(TEST_DIR)/icache_test.elf > $(TEST_DIR)/icache_test.dump
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(TEST_DIR)/icache_test.bin --max-cycles=200000

# 22. D-Cache 測試
#    (1) 單元測試 tb_dcache.v：命中、寫回、byte 寫入、MMIO 旁路、fence.i、等待途中被取消，隨機比對
#    (2) 全 SoC 測試 dcache_test.S（I / D-Cache 都開、延遲 10）
#    預期：兩個都印出 [PASS]
DCACHE_UNIT_DIR = obj_dir_dcache_unit

dcache:
	$(VERILATOR) -Wno-fatal -Wno-lint -I$(V_SRC_DIR) --binary --top-module tb_dcache \
		$(TEST_DIR)/tb_dcache.v -Mdir $(DCACHE_UNIT_DIR) > /dev/null
	./$(DCACHE_UNIT_DIR)/Vtb_dcache | tee $(DCACHE_UNIT_DIR)/result.log
	@grep -q "^\[PASS\]" $(DCACHE_UNIT_DIR)/result.log
	$(MAKE) dcache_soc ICACHE=1 DCACHE=1 IMEM_LATENCY=10 DMEM_LATENCY=10

.PHONY: dcache_soc
dcache_soc: build_sim
	$(RV_GCC) $(BP_ARCH) -o $(TEST_DIR)/dcache_test.elf $(TEST_DIR)/dcache_test.S
	$(RV_OBJCOPY) -O binary $(TEST_DIR)/dcache_test.elf $(TEST_DIR)/dcache_test.bin
	$(RV_OBJDUMP) -d $(TEST_DIR)/dcache_test.elf > $(TEST_DIR)/dcache_test.dump
	mkdir -p log
	./$(SIM_DIR)/V$(TOP_MODULE) $(TEST_DIR)/dcache_test.bin --max-cycles=200000

# 23. 快取效能比較：CoreMark 在 5 種組態下各跑 1 次迭代（參數順序：ICACHE DCACHE 延遲）
cache_bench:
	@for c in "0 0 0" "1 1 0" "0 0 10" "1 0 10" "1 1 10"; do set -- $$c; \
		$(MAKE) coremark ITERATIONS=1 ICACHE=$$1 DCACHE=$$2 IMEM_LATENCY=$$3 DMEM_LATENCY=$$3 > log/bench.log 2>&1 || { tail -5 log/bench.log; exit 1; }; \
		echo "ICACHE=$$1 DCACHE=$$2 LATENCY=$$3 : $$(grep -E '^(Total ticks  |CPI|CoreMark / MHz)' log/console.log | tr -s ' ' | sort -u | tr '\n' ' ')"; \
	done

# 6. 清除暫存檔 (對應你剛剛失敗的 make clean)
clean:
	rm -rf obj_dir obj_dir_csr_unit obj_dir_clint_unit obj_dir_plic_unit obj_dir_bp_unit obj_dir_gpio_unit obj_dir_gptimer_unit obj_dir_uart_unit obj_dir_i2c_unit obj_dir_bootrom_unit obj_dir_icache_unit obj_dir_dcache_unit obj_dir_bootrom obj_dir_ic?_*
	rm -f $(TEST_DIR)/*.elf $(TEST_DIR)/*.bin $(TEST_DIR)/*.dump $(TEST_DIR)/*.hex
	rm -f coremark/*.elf coremark/*.bin coremark/*.dump
	rm -f wave.vcd
	rm -rf isa_build
	