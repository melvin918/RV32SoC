`define ADDR_WIDTH 32
`define DATA_WIDTH 32
`define MEM_SIZE 32'h200000
`define MEM_OFFSET 32'h0
`define PART_ADDR_WIDTH 21
`define ROM_BASE 32'h2000_0000      //boot rom
`define ROM_SIZE 32'h1000           //power of 2

`define R_NUM 32
`define RDATA_WIDTH 32
`define RADDR_WIDTH 5

`define NrDevices 1
`define NrHosts 1
 
`define WRITE_EN 1'b1
`define READ_EN 1'b1
`define WRITE_DISABLE 1'b0
`define READ_DISABLE 1'b0

`define ZERO 32'h0
`define ZERO_REG 0

`define STOP 1
`define NOSTOP 0

`define NOP 32'h00000013        //addi x0,x0,0
`define INST_I_TYPE 7'b0010011
`define INST_R_M_TYPE 7'b0110011
`define INST_L_TYPE 7'b0000011
`define INST_S_TYPE 7'b0100011
`define INST_B_TYPE 7'b1100011

`define INST_J_TYPE_JAL 7'b1101111
`define INST_J_TYPE_JALR 7'b1100111

`define INST_U_TYPE_LUI 7'b0110111
`define INST_U_TYPE_AUIPC 7'b0010111

`define INST_TYPE_SYSTEM 7'b1110011

//--------------------------------------------------------
// i_type
`define INST_ADDI 3'b000
`define INST_ORI 3'b110
`define INST_ANDI 3'b111
`define INST_XORI 3'b100
`define INST_SLLI 3'b001
`define INST_SLTI 3'b010
`define INST_SLTIU 3'b011
`define INST_SRLI_SRAI 3'b101 

`define INST_SRLI 7'b0000000    
`define INST_SRAI 7'b0100000   


// r_type
`define INST_ADD_SUB 3'b000
`define INST_SLL 3'b001
`define INST_SLT 3'b010
`define INST_SLTU 3'b011
`define INST_XOR 3'b100
`define INST_SRL_SRA 3'b101 
`define INST_OR 3'b110
`define INST_AND 3'b111


`define INST_ADD 7'b0000000    
`define INST_SUB 7'b0100000    
`define INST_SRL 7'b0000000    
`define INST_SRA 7'b0100000    


// m_type
`define INST_MUL 3'b000
`define INST_MULH 3'b001
`define INST_MULHSU 3'b010
`define INST_MULHU 3'b011
`define INST_DIV 3'b100
`define INST_DIVU 3'b101 
`define INST_REM 3'b110
`define INST_REMU 3'b111


// l_type
`define INST_LB 3'b000
`define INST_LH 3'b001
`define INST_LW 3'b010
`define INST_LBU 3'b100
`define INST_LHU 3'b101
// l_type_mem_op
`define LB 4'b1001
`define LH 4'b1010
`define LW 4'b1011
`define LBU 4'b1100
`define LHU 4'b1101


// s_type
`define INST_SB 3'b000
`define INST_SH 3'b001
`define INST_SW 3'b010
// s_type_mem_op
`define SB 4'b0001
`define SH 4'b0010
`define SW 4'b0011

`define MEM_NOP 4'b0000
`define RAM_SIZE 4096
`define RAM_ADDR_WIDTH 12


// b_type
`define INST_BEQ 3'b000
`define INST_BNE 3'b001
`define INST_BLT 3'b100
`define INST_BGE 3'b101 
`define INST_BLTU 3'b110
`define INST_BGEU 3'b111


// system_type (csr)
`define INST_CSRRW 3'b001
`define INST_CSRRS 3'b010
`define INST_CSRRC 3'b011
`define INST_CSRRWI 3'b101
`define INST_CSRRSI 3'b110
`define INST_CSRRCI 3'b111

// system_type (funct3 = 000, selected by inst[31:20])
`define INST_CSR_PRIV 3'b000
`define FUNCT12_ECALL 12'h000
`define FUNCT12_MRET 12'h302
`define FUNCT12_EBREAK 12'h001
`define FUNCT12_WFI 12'h105

// fence (runs as nop), fence.i (runs as a jump to pc + 4)
`define INST_TYPE_FENCE 7'b0001111
`define INST_FENCE 3'b000
`define INST_FENCE_I 3'b001
`define JAL_NEXT 32'h0040006F     //jal x0,+4

// bit position in the exception bus (id -> mem -> interrupt_ctrl), at most one bit is set
`define EXC_MRET 0
`define EXC_ECALL 1
`define EXC_EBREAK 2
`define EXC_ILLEGAL 3
`define EXC_INST_MISALIGN 4
`define EXC_INST_FAULT 5
`define EXC_LOAD_MISALIGN 6
`define EXC_LOAD_FAULT 7
`define EXC_STORE_MISALIGN 8
`define EXC_STORE_FAULT 9

//--------------------------------------------------------
// CSR
`define CSR_ADDR_WIDTH 12

// Machine information (Read Only
`define CSR_MVENDORID_ADDR 12'hF11
`define CSR_MARCHID_ADDR 12'hF12
`define CSR_MIMPID_ADDR 12'hF13
`define CSR_MHARTID_ADDR 12'hF14

// Machine Trap setup
`define CSR_MSTATUS_ADDR 12'h300
`define CSR_MISA_ADDR 12'h301
`define CSR_MIE_ADDR 12'h304
`define CSR_MTVEC_ADDR 12'h305
`define CSR_MCOUNTEREN_ADDR 12'h306
`define CSR_MCOUNTINHIBIT_ADDR 12'h320

// Machine Trap Handling
`define CSR_MSCRATCH_ADDR 12'h340
`define CSR_MEPC_ADDR 12'h341
`define CSR_MCAUSE_ADDR 12'h342
`define CSR_MTVAL_ADDR 12'h343
`define CSR_MIP_ADDR 12'h344

// Counters（M-mode
`define CSR_MCYCLE_ADDR 12'hB00
`define CSR_MCYCLEH_ADDR 12'hB80
`define CSR_CYCLE_ADDR 12'hC00
`define CSR_MINSTRET_ADDR 12'hB02
`define CSR_MINSTRETH_ADDR 12'hB82
`define CSR_CYCLEH_ADDR 12'hC80
`define CSR_INSTRET_ADDR 12'hC02
`define CSR_INSTRETH_ADDR 12'hC82
