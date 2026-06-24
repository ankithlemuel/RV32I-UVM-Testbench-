`uvm_analysis_imp_decl(_monitor)
`uvm_analysis_imp_decl(_seqitem)

class cpu_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(cpu_scoreboard)

  localparam int unsigned RES_UNUSED   = 0;
  localparam int unsigned RES_ZERO     = 1;
  localparam int unsigned RES_ONE      = 2;
  localparam int unsigned RES_ALL_ONES = 3;
  localparam int unsigned RES_MAX_POS  = 4;
  localparam int unsigned RES_MIN_NEG  = 5;
  localparam int unsigned RES_POS_MISC = 6;
  localparam int unsigned RES_NEG_MISC = 7;

  localparam int unsigned MEM_NONE = 0;
  localparam int unsigned MEM_LB   = 1;
  localparam int unsigned MEM_LH   = 2;
  localparam int unsigned MEM_LW   = 3;
  localparam int unsigned MEM_LBU  = 4;
  localparam int unsigned MEM_LHU  = 5;
  localparam int unsigned MEM_SB   = 6;
  localparam int unsigned MEM_SH   = 7;
  localparam int unsigned MEM_SW   = 8;

  localparam int unsigned PC_SEQ       = 0;
  localparam int unsigned PC_FWD_SHORT = 1;
  localparam int unsigned PC_FWD_LONG  = 2;
  localparam int unsigned PC_BACKWARD  = 3;
  localparam int unsigned PC_REG_JUMP  = 4;

  localparam int unsigned OP_NONE  = 0;
  localparam int unsigned OP_ADD   = 1;
  localparam int unsigned OP_SUB   = 2;
  localparam int unsigned OP_XOR   = 3;
  localparam int unsigned OP_OR    = 4;
  localparam int unsigned OP_AND   = 5;
  localparam int unsigned OP_SLL   = 6;
  localparam int unsigned OP_SRL   = 7;
  localparam int unsigned OP_SRA   = 8;
  localparam int unsigned OP_SLT   = 9;
  localparam int unsigned OP_SLTU  = 10;
  localparam int unsigned OP_ADDI  = 11;
  localparam int unsigned OP_XORI  = 12;
  localparam int unsigned OP_ORI   = 13;
  localparam int unsigned OP_ANDI  = 14;
  localparam int unsigned OP_SLLI  = 15;
  localparam int unsigned OP_SRLI  = 16;
  localparam int unsigned OP_SRAI  = 17;
  localparam int unsigned OP_SLTI  = 18;
  localparam int unsigned OP_SLTIU = 19;
  localparam int unsigned OP_LB    = 20;
  localparam int unsigned OP_LH    = 21;
  localparam int unsigned OP_LW    = 22;
  localparam int unsigned OP_LBU   = 23;
  localparam int unsigned OP_LHU   = 24;
  localparam int unsigned OP_SB    = 25;
  localparam int unsigned OP_SH    = 26;
  localparam int unsigned OP_SW    = 27;
  localparam int unsigned OP_BEQ   = 28;
  localparam int unsigned OP_BNE   = 29;
  localparam int unsigned OP_BLT   = 30;
  localparam int unsigned OP_BGE   = 31;
  localparam int unsigned OP_BLTU  = 32;
  localparam int unsigned OP_BGEU  = 33;
  localparam int unsigned OP_LUI   = 34;
  localparam int unsigned OP_AUIPC = 35;
  localparam int unsigned OP_JAL   = 36;
  localparam int unsigned OP_JALR  = 37;

  localparam int unsigned REL_NA = 0;
  localparam int unsigned REL_LT = 1;
  localparam int unsigned REL_EQ = 2;
  localparam int unsigned REL_GT = 3;

  localparam int unsigned SHAMT_NA    = 0;
  localparam int unsigned SHAMT_ZERO  = 1;
  localparam int unsigned SHAMT_ONE   = 2;
  localparam int unsigned SHAMT_MID   = 3;
  localparam int unsigned SHAMT_THIRTY_ONE = 4;

  localparam int unsigned SIGN_ZERO = 0;
  localparam int unsigned SIGN_POS  = 1;
  localparam int unsigned SIGN_NEG  = 2;

  localparam int unsigned WB_NONE  = 0;
  localparam int unsigned WB_ALU   = 1;
  localparam int unsigned WB_MEM   = 2;
  localparam int unsigned WB_LINK  = 3;
  localparam int unsigned WB_LUI   = 4;
  localparam int unsigned WB_AUIPC = 5;

  localparam int unsigned LOAD_EXT_NA       = 0;
  localparam int unsigned LOAD_EXT_SIGNED   = 1;
  localparam int unsigned LOAD_EXT_UNSIGNED = 2;
  localparam int unsigned LOAD_EXT_WORD     = 3;

  localparam int unsigned LINK_NA    = 0;
  localparam int unsigned LINK_X0    = 1;
  localparam int unsigned LINK_X1    = 2;
  localparam int unsigned LINK_OTHER = 3;

  localparam int unsigned DEP_NONE = 0;
  localparam int unsigned DEP_RS1  = 1;
  localparam int unsigned DEP_RS2  = 2;
  localparam int unsigned DEP_BOTH = 3;

  uvm_analysis_imp_monitor #(retire_txn,   cpu_scoreboard) monitor_imp;
  uvm_analysis_imp_seqitem #(cpu_seq_item, cpu_scoreboard) seqitem_imp;

  logic [31:0] exp_pc = 32'h0;
  logic [31:0] exp_regfile [32];
  bit          reg_known   [32];
  logic [7:0]  exp_dmem [logic [31:0]];

  cpu_seq_item item_q [$];
  retire_txn   txn_q  [$];

  int pass_count = 0;
  int fail_count = 0;
  logic [4:0] prev_rd = 5'd0;
  bit         prev_rd_valid = 1'b0;

  covergroup control_cg with function sample(
    bit [6:0]       opcode,
    bit [2:0]       funct3,
    bit             branch_taken,
    int unsigned    pc_kind,
    bit             same_src,
    bit             passed
  );
    option.per_instance = 1;

    cp_opcode: coverpoint opcode {
      bins alu_r  = {7'b0110011};
      bins alu_i  = {7'b0010011};
      bins load   = {7'b0000011};
      bins store  = {7'b0100011};
      bins branch = {7'b1100011};
      bins lui    = {7'b0110111};
      bins auipc  = {7'b0010111};
      bins jal    = {7'b1101111};
      bins jalr   = {7'b1100111};
    }

    cp_branch_type: coverpoint funct3 iff (opcode == 7'b1100011) {
      bins beq  = {3'b000};
      bins bne  = {3'b001};
      bins blt  = {3'b100};
      bins bge  = {3'b101};
      bins bltu = {3'b110};
      bins bgeu = {3'b111};
    }

    cp_branch_taken: coverpoint branch_taken iff (opcode == 7'b1100011) {
      bins not_taken = {0};
      bins taken     = {1};
    }

    cp_pc_kind: coverpoint pc_kind {
      bins seq       = {PC_SEQ};
      bins fwd_short = {PC_FWD_SHORT};
      bins fwd_long  = {PC_FWD_LONG};
      bins backward  = {PC_BACKWARD};
      bins reg_jump  = {PC_REG_JUMP};
    }

    cp_same_src: coverpoint same_src iff
      (opcode inside {7'b0110011, 7'b0100011, 7'b1100011}) {
      bins no  = {0};
      bins yes = {1};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_branch_type_taken: cross cp_branch_type, cp_branch_taken;
  endgroup

  covergroup result_cg with function sample(
    bit [6:0]       opcode,
    bit [2:0]       funct3,
    bit [4:0]       rd,
    bit             rd_eq_rs1,
    bit             rd_eq_rs2,
    int unsigned    result_kind,
    bit             passed
  );
    option.per_instance = 1;

    cp_result_opcode: coverpoint opcode iff (result_kind != RES_UNUSED) {
      bins alu_r = {7'b0110011};
      bins alu_i = {7'b0010011};
      bins load  = {7'b0000011};
      bins lui   = {7'b0110111};
      bins auipc = {7'b0010111};
      bins jal   = {7'b1101111};
      bins jalr  = {7'b1100111};
    }

    cp_alu_r_fn3: coverpoint funct3 iff (opcode == 7'b0110011) {
      bins addsub = {3'b000};
      bins sll    = {3'b001};
      bins slt    = {3'b010};
      bins sltu   = {3'b011};
      bins xor_   = {3'b100};
      bins srx    = {3'b101};
      bins or_    = {3'b110};
      bins and_   = {3'b111};
    }

    cp_alu_i_fn3: coverpoint funct3 iff (opcode == 7'b0010011) {
      bins addi  = {3'b000};
      bins slli  = {3'b001};
      bins slti  = {3'b010};
      bins sltiu = {3'b011};
      bins xori  = {3'b100};
      bins srxi  = {3'b101};
      bins ori   = {3'b110};
      bins andi  = {3'b111};
    }

    cp_rd_bucket: coverpoint rd iff (result_kind != RES_UNUSED) {
      bins x0   = {5'd0};
      bins low  = {[5'd1:5'd10]};
      bins mid  = {[5'd11:5'd20]};
      bins high = {[5'd21:5'd31]};
    }

    cp_result_kind: coverpoint result_kind iff (result_kind != RES_UNUSED) {
      bins zero     = {RES_ZERO};
      bins one      = {RES_ONE};
      bins all_ones = {RES_ALL_ONES};
      bins max_pos  = {RES_MAX_POS};
      bins min_neg  = {RES_MIN_NEG};
      bins pos_misc = {RES_POS_MISC};
      bins neg_misc = {RES_NEG_MISC};
    }

    cp_rd_eq_rs1: coverpoint rd_eq_rs1 iff (result_kind != RES_UNUSED) {
      bins no  = {0};
      bins yes = {1};
    }

    cp_rd_eq_rs2: coverpoint rd_eq_rs2 iff (opcode == 7'b0110011) {
      bins no  = {0};
      bins yes = {1};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_result_kind_by_opcode: cross cp_result_opcode, cp_result_kind {
      // LUI writes a 20-bit upper immediate with 12 trailing zeros, so
      // 0x00000001, 0xFFFFFFFF, and 0x7FFFFFFF cannot be produced.
      ignore_bins lui_unreachable =
        binsof(cp_result_opcode.lui) &&
        (binsof(cp_result_kind.one) ||
         binsof(cp_result_kind.all_ones) ||
         binsof(cp_result_kind.max_pos));

      // AUIPC adds the aligned instruction PC to an upper immediate.
      // Within this TB that still leaves 0x00000001, 0xFFFFFFFF,
      // and 0x7FFFFFFF unreachable.
      ignore_bins auipc_unreachable =
        binsof(cp_result_opcode.auipc) &&
        (binsof(cp_result_kind.one) ||
         binsof(cp_result_kind.all_ones) ||
         binsof(cp_result_kind.max_pos));

      // JAL/JALR write PC+4 into rd. In this environment instructions retire
      // from aligned low addresses, so only positive non-special values occur.
      ignore_bins jal_unreachable =
        binsof(cp_result_opcode.jal) &&
        (binsof(cp_result_kind.zero) ||
         binsof(cp_result_kind.one) ||
         binsof(cp_result_kind.all_ones) ||
         binsof(cp_result_kind.max_pos) ||
         binsof(cp_result_kind.min_neg) ||
         binsof(cp_result_kind.neg_misc));

      ignore_bins jalr_unreachable =
        binsof(cp_result_opcode.jalr) &&
        (binsof(cp_result_kind.zero) ||
         binsof(cp_result_kind.one) ||
         binsof(cp_result_kind.all_ones) ||
         binsof(cp_result_kind.max_pos) ||
         binsof(cp_result_kind.min_neg) ||
         binsof(cp_result_kind.neg_misc));
    }
  endgroup

  covergroup memory_cg with function sample(
    int unsigned    mem_kind,
    bit [1:0]       addr_lsb,
    bit [3:0]       byte_enable,
    bit             passed
  );
    option.per_instance = 1;

    cp_mem_kind: coverpoint mem_kind {
      bins lb  = {MEM_LB};
      bins lh  = {MEM_LH};
      bins lw  = {MEM_LW};
      bins lbu = {MEM_LBU};
      bins lhu = {MEM_LHU};
      bins sb  = {MEM_SB};
      bins sh  = {MEM_SH};
      bins sw  = {MEM_SW};
    }

    cp_byte_lane: coverpoint addr_lsb iff
      (mem_kind inside {MEM_LB, MEM_LBU, MEM_SB}) {
      bins lane0 = {2'b00};
      bins lane1 = {2'b01};
      bins lane2 = {2'b10};
      bins lane3 = {2'b11};
    }

    cp_half_lane: coverpoint addr_lsb iff
      (mem_kind inside {MEM_LH, MEM_LHU, MEM_SH}) {
      bins low_half  = {2'b00};
      bins high_half = {2'b10};
    }

    cp_word_lane: coverpoint addr_lsb iff
      (mem_kind inside {MEM_LW, MEM_SW}) {
      bins aligned = {2'b00};
    }

    cp_store_be: coverpoint byte_enable iff
      (mem_kind inside {MEM_SB, MEM_SH, MEM_SW}) {
      bins lane0     = {4'b0001};
      bins lane1     = {4'b0010};
      bins lane2     = {4'b0100};
      bins lane3     = {4'b1000};
      bins low_half  = {4'b0011};
      bins high_half = {4'b1100};
      bins full_word = {4'b1111};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }
  endgroup

  covergroup op_detail_cg with function sample(
    int unsigned op_kind,
    bit          passed
  );
    option.per_instance = 1;

    cp_op_kind: coverpoint op_kind {
      bins add   = {OP_ADD};
      bins sub   = {OP_SUB};
      bins xor_  = {OP_XOR};
      bins or_   = {OP_OR};
      bins and_  = {OP_AND};
      bins sll   = {OP_SLL};
      bins srl   = {OP_SRL};
      bins sra   = {OP_SRA};
      bins slt   = {OP_SLT};
      bins sltu  = {OP_SLTU};
      bins addi  = {OP_ADDI};
      bins xori  = {OP_XORI};
      bins ori   = {OP_ORI};
      bins andi  = {OP_ANDI};
      bins slli  = {OP_SLLI};
      bins srli  = {OP_SRLI};
      bins srai  = {OP_SRAI};
      bins slti  = {OP_SLTI};
      bins sltiu = {OP_SLTIU};
      bins lb    = {OP_LB};
      bins lh    = {OP_LH};
      bins lw    = {OP_LW};
      bins lbu   = {OP_LBU};
      bins lhu   = {OP_LHU};
      bins sb    = {OP_SB};
      bins sh    = {OP_SH};
      bins sw    = {OP_SW};
      bins beq   = {OP_BEQ};
      bins bne   = {OP_BNE};
      bins blt   = {OP_BLT};
      bins bge   = {OP_BGE};
      bins bltu  = {OP_BLTU};
      bins bgeu  = {OP_BGEU};
      bins lui   = {OP_LUI};
      bins auipc = {OP_AUIPC};
      bins jal   = {OP_JAL};
      bins jalr  = {OP_JALR};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }
  endgroup

  covergroup control_path_cg with function sample(
    int unsigned op_kind,
    bit          branch_taken,
    bit [2:0]    aluop,
    bit [3:0]    alu_ctrl,
    bit [1:0]    memtoreg,
    bit          alu_src,
    bit          branch,
    bit          mux_inp,
    bit [1:0]    wb_u_control,
    bit          flush_fetch,
    bit          passed
  );
    option.per_instance = 1;

    cp_aluop_rtype: coverpoint aluop iff
      (op_kind inside {
        OP_ADD, OP_SUB, OP_XOR, OP_OR, OP_AND,
        OP_SLL, OP_SRL, OP_SRA, OP_SLT, OP_SLTU
      }) {
      bins rtype = {3'b000};
    }

    cp_aluop_itype: coverpoint aluop iff
      (op_kind inside {
        OP_ADDI, OP_XORI, OP_ORI, OP_ANDI,
        OP_SLLI, OP_SRLI, OP_SRAI, OP_SLTI, OP_SLTIU,
        OP_JALR
      }) {
      bins itype = {3'b001};
    }

    cp_aluop_load: coverpoint aluop iff
      (op_kind inside {OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU}) {
      bins load = {3'b010};
    }

    cp_aluop_store: coverpoint aluop iff
      (op_kind inside {OP_SB, OP_SH, OP_SW}) {
      bins store = {3'b011};
    }

    cp_aluop_branch: coverpoint aluop iff
      (op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) {
      bins branch = {3'b100};
    }

    cp_aluop_jal: coverpoint aluop iff (op_kind == OP_JAL) {
      bins jal = {3'b101};
    }

    cp_aluop_lui: coverpoint aluop iff (op_kind == OP_LUI) {
      bins lui = {3'b110};
    }

    cp_aluop_auipc: coverpoint aluop iff (op_kind == OP_AUIPC) {
      bins auipc = {3'b000};
    }

    cp_add_ctrl: coverpoint alu_ctrl iff
      (op_kind inside {
        OP_ADD, OP_ADDI,
        OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU,
        OP_SB, OP_SH, OP_SW,
        OP_AUIPC, OP_JAL, OP_JALR
      }) {
      bins add_path = {4'b0000};
    }

    cp_sub_ctrl: coverpoint alu_ctrl iff (op_kind == OP_SUB) {
      bins sub_path = {4'b0001};
    }

    cp_xor_ctrl: coverpoint alu_ctrl iff (op_kind inside {OP_XOR, OP_XORI}) {
      bins xor_path = {4'b0010};
    }

    cp_or_ctrl: coverpoint alu_ctrl iff (op_kind inside {OP_OR, OP_ORI}) {
      bins or_path = {4'b0011};
    }

    cp_and_ctrl: coverpoint alu_ctrl iff (op_kind inside {OP_AND, OP_ANDI}) {
      bins and_path = {4'b0100};
    }

    cp_sll_ctrl: coverpoint alu_ctrl iff (op_kind inside {OP_SLL, OP_SLLI}) {
      bins sll_path = {4'b0101};
    }

    cp_srl_ctrl: coverpoint alu_ctrl iff (op_kind inside {OP_SRL, OP_SRLI}) {
      bins srl_path = {4'b0110};
    }

    cp_sra_ctrl: coverpoint alu_ctrl iff (op_kind inside {OP_SRA, OP_SRAI}) {
      bins sra_path = {4'b0111};
    }

    cp_slt_ctrl: coverpoint alu_ctrl iff (op_kind inside {OP_SLT, OP_SLTI}) {
      bins slt_path = {4'b1000};
    }

    cp_sltu_ctrl: coverpoint alu_ctrl iff (op_kind inside {OP_SLTU, OP_SLTIU}) {
      bins sltu_path = {4'b1001};
    }

    cp_beq_ctrl: coverpoint alu_ctrl iff (op_kind == OP_BEQ) {
      bins beq_path = {4'b1010};
    }

    cp_bne_ctrl: coverpoint alu_ctrl iff (op_kind == OP_BNE) {
      bins bne_path = {4'b1011};
    }

    cp_blt_ctrl: coverpoint alu_ctrl iff (op_kind == OP_BLT) {
      bins blt_path = {4'b1100};
    }

    cp_bge_ctrl: coverpoint alu_ctrl iff (op_kind == OP_BGE) {
      bins bge_path = {4'b1101};
    }

    cp_bltu_ctrl: coverpoint alu_ctrl iff (op_kind == OP_BLTU) {
      bins bltu_path = {4'b1110};
    }

    cp_bgeu_ctrl: coverpoint alu_ctrl iff (op_kind == OP_BGEU) {
      bins bgeu_path = {4'b1111};
    }

    cp_memtoreg_alu: coverpoint memtoreg iff
      (op_kind inside {
        OP_ADD, OP_SUB, OP_XOR, OP_OR, OP_AND,
        OP_SLL, OP_SRL, OP_SRA, OP_SLT, OP_SLTU,
        OP_ADDI, OP_XORI, OP_ORI, OP_ANDI,
        OP_SLLI, OP_SRLI, OP_SRAI, OP_SLTI, OP_SLTIU
      }) {
      bins alu = {2'b00};
    }

    cp_memtoreg_mem: coverpoint memtoreg iff
      (op_kind inside {OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU}) {
      bins mem = {2'b01};
    }

    cp_memtoreg_aux: coverpoint memtoreg iff
      (op_kind inside {OP_LUI, OP_AUIPC, OP_JAL, OP_JALR}) {
      bins aux = {2'b10};
    }

    cp_memtoreg_none: coverpoint memtoreg iff
      (op_kind inside {OP_SB, OP_SH, OP_SW, OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) {
      bins none = {2'b11};
    }

    cp_alu_src_reg: coverpoint alu_src iff
      (op_kind inside {
        OP_ADD, OP_SUB, OP_XOR, OP_OR, OP_AND,
        OP_SLL, OP_SRL, OP_SRA, OP_SLT, OP_SLTU,
        OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU
      }) {
      bins reg_src = {0};
    }

    cp_alu_src_imm: coverpoint alu_src iff
      (op_kind inside {
        OP_ADDI, OP_XORI, OP_ORI, OP_ANDI,
        OP_SLLI, OP_SRLI, OP_SRAI, OP_SLTI, OP_SLTIU,
        OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU,
        OP_SB, OP_SH, OP_SW,
        OP_LUI, OP_AUIPC, OP_JAL, OP_JALR
      }) {
      bins imm = {1};
    }

    cp_branch_yes: coverpoint branch iff
      (op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) {
      bins yes = {1};
    }

    cp_branch_no: coverpoint branch iff
      (op_kind inside {
        OP_ADD, OP_SUB, OP_XOR, OP_OR, OP_AND,
        OP_SLL, OP_SRL, OP_SRA, OP_SLT, OP_SLTU,
        OP_ADDI, OP_XORI, OP_ORI, OP_ANDI,
        OP_SLLI, OP_SRLI, OP_SRAI, OP_SLTI, OP_SLTIU,
        OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU,
        OP_SB, OP_SH, OP_SW,
        OP_LUI, OP_AUIPC, OP_JAL, OP_JALR
      }) {
      bins no = {0};
    }

    cp_mux_jalr: coverpoint mux_inp iff (op_kind == OP_JALR) {
      bins jalr_target = {1};
    }

    cp_mux_other: coverpoint mux_inp iff (op_kind != OP_JALR) {
      bins non_jalr = {0};
    }

    cp_u_link: coverpoint wb_u_control iff (op_kind inside {OP_JAL, OP_JALR}) {
      bins link = {2'b00};
    }

    cp_u_lui: coverpoint wb_u_control iff (op_kind == OP_LUI) {
      bins lui = {2'b01};
    }

    cp_u_auipc: coverpoint wb_u_control iff (op_kind == OP_AUIPC) {
      bins auipc = {2'b10};
    }

    cp_jump_flush: coverpoint flush_fetch iff (op_kind inside {OP_JAL, OP_JALR}) {
      bins yes = {1};
    }

    cp_taken_branch_flush: coverpoint flush_fetch iff
      ((op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) &&
       branch_taken) {
      bins yes = {1};
    }

    cp_fall_branch_no_flush: coverpoint flush_fetch iff
      ((op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) &&
       !branch_taken) {
      bins no = {0};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }
  endgroup

  covergroup alu_corner_cg with function sample(
    int unsigned op_kind,
    int unsigned src1_kind,
    int unsigned src2_kind,
    int unsigned result_kind,
    bit          addsub_wrap,
    bit          passed
  );
    option.per_instance = 1;

    cp_alu_op: coverpoint op_kind iff
      (op_kind inside {
        OP_ADD, OP_SUB, OP_XOR, OP_OR, OP_AND,
        OP_SLL, OP_SRL, OP_SRA, OP_SLT, OP_SLTU,
        OP_ADDI, OP_XORI, OP_ORI, OP_ANDI,
        OP_SLLI, OP_SRLI, OP_SRAI, OP_SLTI, OP_SLTIU
      }) {
      bins add   = {OP_ADD};
      bins sub   = {OP_SUB};
      bins xor_  = {OP_XOR};
      bins or_   = {OP_OR};
      bins and_  = {OP_AND};
      bins sll   = {OP_SLL};
      bins srl   = {OP_SRL};
      bins sra   = {OP_SRA};
      bins slt   = {OP_SLT};
      bins sltu  = {OP_SLTU};
      bins addi  = {OP_ADDI};
      bins xori  = {OP_XORI};
      bins ori   = {OP_ORI};
      bins andi  = {OP_ANDI};
      bins slli  = {OP_SLLI};
      bins srli  = {OP_SRLI};
      bins srai  = {OP_SRAI};
      bins slti  = {OP_SLTI};
      bins sltiu = {OP_SLTIU};
    }

    cp_src1_kind: coverpoint src1_kind {
      bins zero     = {RES_ZERO};
      bins one      = {RES_ONE};
      bins all_ones = {RES_ALL_ONES};
      bins max_pos  = {RES_MAX_POS};
      bins min_neg  = {RES_MIN_NEG};
      bins pos_misc = {RES_POS_MISC};
      bins neg_misc = {RES_NEG_MISC};
    }

    cp_src2_kind: coverpoint src2_kind {
      bins zero     = {RES_ZERO};
      bins one      = {RES_ONE};
      bins all_ones = {RES_ALL_ONES};
      bins max_pos  = {RES_MAX_POS};
      bins min_neg  = {RES_MIN_NEG};
      bins pos_misc = {RES_POS_MISC};
      bins neg_misc = {RES_NEG_MISC};
    }

    cp_result_kind: coverpoint result_kind {
      bins zero     = {RES_ZERO};
      bins one      = {RES_ONE};
      bins all_ones = {RES_ALL_ONES};
      bins max_pos  = {RES_MAX_POS};
      bins min_neg  = {RES_MIN_NEG};
      bins pos_misc = {RES_POS_MISC};
      bins neg_misc = {RES_NEG_MISC};
    }

    cp_addsub_op: coverpoint op_kind iff (op_kind inside {OP_ADD, OP_SUB, OP_ADDI}) {
      bins add  = {OP_ADD};
      bins sub  = {OP_SUB};
      bins addi = {OP_ADDI};
    }

    cp_addsub_wrap: coverpoint addsub_wrap iff (op_kind inside {OP_ADD, OP_SUB, OP_ADDI}) {
      bins no  = {0};
      bins yes = {1};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_addsub_wrap: cross cp_addsub_op, cp_addsub_wrap;
  endgroup

  covergroup shift_cg with function sample(
    int unsigned op_kind,
    int unsigned shamt_kind,
    int unsigned src1_sign,
    int unsigned result_sign,
    bit          passed
  );
    option.per_instance = 1;

    cp_shift_op: coverpoint op_kind {
      bins sll  = {OP_SLL};
      bins slli = {OP_SLLI};
      bins srl  = {OP_SRL};
      bins srli = {OP_SRLI};
      bins sra  = {OP_SRA};
      bins srai = {OP_SRAI};
    }

    cp_right_shift_op: coverpoint op_kind iff
      (op_kind inside {OP_SRL, OP_SRLI, OP_SRA, OP_SRAI}) {
      bins srl  = {OP_SRL};
      bins srli = {OP_SRLI};
      bins sra  = {OP_SRA};
      bins srai = {OP_SRAI};
    }

    cp_shamt_kind: coverpoint shamt_kind {
      bins zero       = {SHAMT_ZERO};
      bins one        = {SHAMT_ONE};
      bins middle     = {SHAMT_MID};
      bins thirty_one = {SHAMT_THIRTY_ONE};
    }

    cp_src1_sign: coverpoint src1_sign {
      bins zero = {SIGN_ZERO};
      bins pos  = {SIGN_POS};
      bins neg  = {SIGN_NEG};
    }

    cp_result_sign: coverpoint result_sign {
      bins zero = {SIGN_ZERO};
      bins pos  = {SIGN_POS};
      bins neg  = {SIGN_NEG};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_shift_amount: cross cp_shift_op, cp_shamt_kind;
    x_right_shift_sign: cross cp_right_shift_op, cp_src1_sign;
  endgroup

  covergroup compare_cg with function sample(
    int unsigned op_kind,
    int unsigned signed_rel,
    int unsigned unsigned_rel,
    int unsigned result_kind,
    bit          branch_taken,
    bit          passed
  );
    option.per_instance = 1;

    cp_signed_cmp_op: coverpoint op_kind iff
      (op_kind inside {OP_SLT, OP_SLTI, OP_BLT, OP_BGE}) {
      bins slt  = {OP_SLT};
      bins slti = {OP_SLTI};
      bins blt  = {OP_BLT};
      bins bge  = {OP_BGE};
    }

    cp_signed_rel: coverpoint signed_rel iff
      (op_kind inside {OP_SLT, OP_SLTI, OP_BLT, OP_BGE}) {
      bins lt = {REL_LT};
      bins eq = {REL_EQ};
      bins gt = {REL_GT};
    }

    cp_unsigned_cmp_op: coverpoint op_kind iff
      (op_kind inside {OP_SLTU, OP_SLTIU, OP_BLTU, OP_BGEU}) {
      bins sltu  = {OP_SLTU};
      bins sltiu = {OP_SLTIU};
      bins bltu  = {OP_BLTU};
      bins bgeu  = {OP_BGEU};
    }

    cp_unsigned_rel: coverpoint unsigned_rel iff
      (op_kind inside {OP_SLTU, OP_SLTIU, OP_BLTU, OP_BGEU}) {
      bins lt = {REL_LT};
      bins eq = {REL_EQ};
      bins gt = {REL_GT};
    }

    cp_eq_branch_op: coverpoint op_kind iff (op_kind inside {OP_BEQ, OP_BNE}) {
      bins beq = {OP_BEQ};
      bins bne = {OP_BNE};
    }

    cp_eq_branch_taken: coverpoint branch_taken iff (op_kind inside {OP_BEQ, OP_BNE}) {
      bins not_taken = {0};
      bins taken     = {1};
    }

    cp_cmp_result_op: coverpoint op_kind iff
      (op_kind inside {OP_SLT, OP_SLTI, OP_SLTU, OP_SLTIU}) {
      bins slt   = {OP_SLT};
      bins slti  = {OP_SLTI};
      bins sltu  = {OP_SLTU};
      bins sltiu = {OP_SLTIU};
    }

    cp_cmp_result: coverpoint result_kind iff
      (op_kind inside {OP_SLT, OP_SLTI, OP_SLTU, OP_SLTIU}) {
      bins zero = {RES_ZERO};
      bins one  = {RES_ONE};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_signed_rel: cross cp_signed_cmp_op, cp_signed_rel;
    x_unsigned_rel: cross cp_unsigned_cmp_op, cp_unsigned_rel;
    x_eq_branch_taken: cross cp_eq_branch_op, cp_eq_branch_taken;
    x_cmp_result: cross cp_cmp_result_op, cp_cmp_result;
  endgroup

  covergroup control_flow_cg with function sample(
    int unsigned op_kind,
    bit          branch_taken,
    int unsigned pc_kind,
    int unsigned link_rd_kind,
    bit          flush_fetch,
    bit          passed
  );
    option.per_instance = 1;

    cp_flow_op: coverpoint op_kind iff
      (op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU, OP_JAL, OP_JALR}) {
      bins beq  = {OP_BEQ};
      bins bne  = {OP_BNE};
      bins blt  = {OP_BLT};
      bins bge  = {OP_BGE};
      bins bltu = {OP_BLTU};
      bins bgeu = {OP_BGEU};
      bins jal  = {OP_JAL};
      bins jalr = {OP_JALR};
    }

    cp_branch_op: coverpoint op_kind iff
      (op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) {
      bins beq  = {OP_BEQ};
      bins bne  = {OP_BNE};
      bins blt  = {OP_BLT};
      bins bge  = {OP_BGE};
      bins bltu = {OP_BLTU};
      bins bgeu = {OP_BGEU};
    }

    cp_branch_taken: coverpoint branch_taken iff
      (op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) {
      bins not_taken = {0};
      bins taken     = {1};
    }

    cp_pc_kind: coverpoint pc_kind {
      bins seq       = {PC_SEQ};
      bins fwd_short = {PC_FWD_SHORT};
      bins fwd_long  = {PC_FWD_LONG};
      bins backward  = {PC_BACKWARD};
      bins reg_jump  = {PC_REG_JUMP};
    }

    cp_link_rd: coverpoint link_rd_kind iff (op_kind inside {OP_JAL, OP_JALR}) {
      bins x0    = {LINK_X0};
      bins x1    = {LINK_X1};
      bins other = {LINK_OTHER};
    }

    cp_jump_flush: coverpoint flush_fetch iff (op_kind inside {OP_JAL, OP_JALR}) {
      bins yes = {1};
    }

    cp_taken_branch_flush: coverpoint flush_fetch iff
      ((op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) &&
       branch_taken) {
      bins yes = {1};
    }

    cp_fall_branch_no_flush: coverpoint flush_fetch iff
      ((op_kind inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}) &&
       !branch_taken) {
      bins no = {0};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_branch_taken: cross cp_branch_op, cp_branch_taken;
  endgroup

  covergroup wb_src_cg with function sample(
    bit [6:0]    opcode,
    int unsigned wb_src,
    int unsigned link_rd_kind,
    bit          passed
  );
    option.per_instance = 1;

    cp_alu_wb: coverpoint wb_src iff (opcode inside {7'b0110011, 7'b0010011}) {
      bins alu = {WB_ALU};
    }

    cp_load_wb: coverpoint wb_src iff (opcode == 7'b0000011) {
      bins mem = {WB_MEM};
    }

    cp_lui_wb: coverpoint wb_src iff (opcode == 7'b0110111) {
      bins lui = {WB_LUI};
    }

    cp_auipc_wb: coverpoint wb_src iff (opcode == 7'b0010111) {
      bins auipc = {WB_AUIPC};
    }

    cp_jal_wb: coverpoint wb_src iff (opcode == 7'b1101111) {
      bins link = {WB_LINK};
    }

    cp_jalr_wb: coverpoint wb_src iff (opcode == 7'b1100111) {
      bins link = {WB_LINK};
    }

    cp_link_rd: coverpoint link_rd_kind iff (wb_src == WB_LINK) {
      bins x0    = {LINK_X0};
      bins x1    = {LINK_X1};
      bins other = {LINK_OTHER};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }
  endgroup

  covergroup load_data_cg with function sample(
    int unsigned op_kind,
    bit [1:0]    addr_lsb,
    int unsigned ext_mode,
    int unsigned piece_sign,
    int unsigned result_sign,
    bit          passed
  );
    option.per_instance = 1;

    cp_load_op: coverpoint op_kind {
      bins lb  = {OP_LB};
      bins lh  = {OP_LH};
      bins lw  = {OP_LW};
      bins lbu = {OP_LBU};
      bins lhu = {OP_LHU};
    }

    cp_byte_lane: coverpoint addr_lsb iff (op_kind inside {OP_LB, OP_LBU}) {
      bins lane0 = {2'b00};
      bins lane1 = {2'b01};
      bins lane2 = {2'b10};
      bins lane3 = {2'b11};
    }

    cp_half_lane: coverpoint addr_lsb iff (op_kind inside {OP_LH, OP_LHU}) {
      bins low_half  = {2'b00};
      bins high_half = {2'b10};
    }

    cp_ext_mode: coverpoint ext_mode {
      bins signed_ = {LOAD_EXT_SIGNED};
      bins unsigned_ = {LOAD_EXT_UNSIGNED};
      bins word = {LOAD_EXT_WORD};
    }

    cp_piece_sign: coverpoint piece_sign iff (op_kind inside {OP_LB, OP_LH, OP_LBU, OP_LHU}) {
      bins pos = {SIGN_ZERO, SIGN_POS};
      bins neg = {SIGN_NEG};
    }

    cp_result_sign: coverpoint result_sign {
      bins zero = {SIGN_ZERO};
      bins pos  = {SIGN_POS};
      bins neg  = {SIGN_NEG};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_load_result_sign: cross cp_load_op, cp_result_sign {
      ignore_bins unsigned_neg =
        (binsof(cp_load_op.lbu) || binsof(cp_load_op.lhu)) &&
        binsof(cp_result_sign.neg);
    }
  endgroup

  covergroup store_data_cg with function sample(
    int unsigned op_kind,
    bit [1:0]    addr_lsb,
    bit [3:0]    byte_enable,
    int unsigned src_kind,
    bit          passed
  );
    option.per_instance = 1;

    cp_store_op: coverpoint op_kind {
      bins sb = {OP_SB};
      bins sh = {OP_SH};
      bins sw = {OP_SW};
    }

    cp_byte_lane: coverpoint addr_lsb iff (op_kind == OP_SB) {
      bins lane0 = {2'b00};
      bins lane1 = {2'b01};
      bins lane2 = {2'b10};
      bins lane3 = {2'b11};
    }

    cp_half_lane: coverpoint addr_lsb iff (op_kind == OP_SH) {
      bins low_half  = {2'b00};
      bins high_half = {2'b10};
    }

    cp_word_lane: coverpoint addr_lsb iff (op_kind == OP_SW) {
      bins aligned = {2'b00};
    }

    cp_store_be: coverpoint byte_enable {
      bins lane0     = {4'b0001};
      bins lane1     = {4'b0010};
      bins lane2     = {4'b0100};
      bins lane3     = {4'b1000};
      bins low_half  = {4'b0011};
      bins high_half = {4'b1100};
      bins full_word = {4'b1111};
    }

    cp_src_kind: coverpoint src_kind {
      bins zero     = {RES_ZERO};
      bins one      = {RES_ONE};
      bins all_ones = {RES_ALL_ONES};
      bins max_pos  = {RES_MAX_POS};
      bins min_neg  = {RES_MIN_NEG};
      bins pos_misc = {RES_POS_MISC};
      bins neg_misc = {RES_NEG_MISC};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_store_src_kind: cross cp_store_op, cp_src_kind;
  endgroup

  covergroup reg_usage_cg with function sample(
    bit [6:0]    opcode,
    bit          uses_rs1,
    bit          uses_rs2,
    bit          writes_rd,
    bit          rs1_is_x0,
    bit          rs2_is_x0,
    bit          rd_is_x0,
    int unsigned dep_kind,
    bit          passed
  );
    option.per_instance = 1;

    cp_rs1_opcode: coverpoint opcode iff (uses_rs1) {
      bins alu_r  = {7'b0110011};
      bins alu_i  = {7'b0010011};
      bins load   = {7'b0000011};
      bins store  = {7'b0100011};
      bins branch = {7'b1100011};
      bins jalr   = {7'b1100111};
    }

    cp_rs1_x0: coverpoint rs1_is_x0 iff (uses_rs1) {
      bins no  = {0};
      bins yes = {1};
    }

    cp_rs2_opcode: coverpoint opcode iff (uses_rs2) {
      bins alu_r  = {7'b0110011};
      bins store  = {7'b0100011};
      bins branch = {7'b1100011};
    }

    cp_rs2_x0: coverpoint rs2_is_x0 iff (uses_rs2) {
      bins no  = {0};
      bins yes = {1};
    }

    cp_rd_opcode: coverpoint opcode iff (writes_rd) {
      bins alu_r = {7'b0110011};
      bins alu_i = {7'b0010011};
      bins load  = {7'b0000011};
      bins lui   = {7'b0110111};
      bins auipc = {7'b0010111};
      bins jal   = {7'b1101111};
      bins jalr  = {7'b1100111};
    }

    cp_rd_x0: coverpoint rd_is_x0 iff (writes_rd) {
      bins no  = {0};
      bins yes = {1};
    }

    cp_dep_kind: coverpoint dep_kind iff (uses_rs1 || uses_rs2) {
      bins none = {DEP_NONE};
      bins rs1  = {DEP_RS1};
      bins rs2  = {DEP_RS2};
      bins both = {DEP_BOTH};
    }

    cp_passed: coverpoint passed {
      ignore_bins fail = {0};
      bins pass = {1};
    }

    x_rs1_x0: cross cp_rs1_opcode, cp_rs1_x0;
    x_rs2_x0: cross cp_rs2_opcode, cp_rs2_x0;
    x_rd_x0: cross cp_rd_opcode, cp_rd_x0;
  endgroup

  function new(string name = "cpu_scoreboard", uvm_component parent = null);
    super.new(name, parent);
    control_cg = new();
    result_cg  = new();
    memory_cg  = new();
    op_detail_cg    = new();
    control_path_cg = new();
    alu_corner_cg   = new();
    shift_cg        = new();
    compare_cg      = new();
    control_flow_cg = new();
    wb_src_cg       = new();
    load_data_cg    = new();
    store_data_cg   = new();
    reg_usage_cg    = new();
  endfunction

  function void build_phase(uvm_phase phase);
    int idx;

    super.build_phase(phase);
    monitor_imp = new("monitor_imp", this);
    seqitem_imp = new("seqitem_imp", this);

    exp_pc = 32'h0;
    prev_rd = 5'd0;
    prev_rd_valid = 1'b0;
    exp_dmem.delete();
    for (idx = 0; idx < 32; idx++) begin
      exp_regfile[idx] = 32'h0;
      reg_known[idx]   = 1'b0;
    end
    reg_known[0] = 1'b1;
  endfunction

  function void write_monitor(retire_txn txn);
    txn_q.push_back(txn);
    try_compare();
  endfunction

  function void write_seqitem(cpu_seq_item item);
    item_q.push_back(item);
    try_compare();
  endfunction

  function void try_compare();
    cpu_seq_item item;
    retire_txn   txn;

    if ((item_q.size() == 0) || (txn_q.size() == 0))
      return;

    while ((item_q.size() > 0) && (txn_q.size() > 0)) begin
      item = item_q[0];
      txn  = txn_q[0];

      if (!txn_matches_item(item, txn)) begin
        txn = txn_q.pop_front();
        `uvm_info("SB_ALIGN", $sformatf(
          "Dropping untracked retire instr=%08h opcode=%07b rd=x%0d",
          txn.instr_word, txn.opcode, txn.rd), UVM_MEDIUM)
        continue;
      end

      item = item_q.pop_front();
      txn  = txn_q.pop_front();
      compare(item, txn);
    end
  endfunction

  function bit txn_matches_item(cpu_seq_item item, retire_txn txn);
    return txn.instr_word === item.to_instr();
  endfunction

  function void compare(cpu_seq_item item, retire_txn txn);
    logic [31:0] expected_result;
    logic [31:0] expected_pc;
    logic [31:0] rs1_v;
    logic [31:0] rs2_v;
    logic [31:0] imm_v;
    int unsigned result_kind;
    int unsigned mem_kind;
    int unsigned pc_kind;
    int unsigned op_kind;
    int unsigned src1_kind;
    int unsigned src2_kind;
    int unsigned shamt_kind;
    int unsigned signed_rel;
    int unsigned unsigned_rel;
    int unsigned wb_src;
    int unsigned link_rd_kind;
    int unsigned load_ext_mode;
    int unsigned load_piece_sign;
    int unsigned result_sign;
    int unsigned store_src_kind;
    int unsigned dep_kind;
    bit          branch_taken;
    bit          uses_rs1;
    bit          uses_rs2;
    bit          writes_rd;
    bit          rs1_is_x0;
    bit          rs2_is_x0;
    bit          rd_is_x0;
    bit          addsub_wrap;
    bit          passed;

    passed          = 1'b1;
    rs1_v           = get_reg_value(item.rs1, item.rs1_val);
    rs2_v           = get_reg_value(item.rs2, item.rs2_val);
    imm_v           = signext12(item.imm);
    expected_result = predict_result(item);
    expected_pc     = predict_pc(item);
    op_kind         = classify_op_kind(item);
    result_kind     = classify_result(item.opcode, expected_result);
    mem_kind        = classify_mem_kind(item.opcode, item.funct3);
    pc_kind         = classify_pc_kind(item.opcode, txn.pc_before, expected_pc);
    branch_taken    = (item.opcode == 7'b1100011) &&
                      (expected_pc != (txn.pc_before + 32'd4));
    src1_kind       = classify_value(rs1_v);
    src2_kind       = classify_value(get_alu_operand_b(item, rs2_v));
    shamt_kind      = classify_shamt(item, rs2_v);
    signed_rel      = classify_signed_relation(op_kind, rs1_v, rs2_v, imm_v);
    unsigned_rel    = classify_unsigned_relation(op_kind, rs1_v, rs2_v, imm_v);
    wb_src          = classify_wb_source(txn);
    link_rd_kind    = classify_link_rd(item);
    load_ext_mode   = classify_load_ext_mode(op_kind);
    load_piece_sign = classify_load_piece_sign(item);
    result_sign     = classify_sign_kind(expected_result);
    store_src_kind  = classify_value(rs2_v);
    dep_kind        = classify_dep_kind(item);
    uses_rs1        = opcode_uses_rs1(item.opcode);
    uses_rs2        = opcode_uses_rs2(item.opcode);
    writes_rd       = opcode_writes_rd(item.opcode);
    rs1_is_x0       = (item.rs1 == 5'd0);
    rs2_is_x0       = (item.rs2 == 5'd0);
    rd_is_x0        = (item.rd == 5'd0);
    addsub_wrap     = classify_addsub_wrap(op_kind, rs1_v, rs2_v, imm_v, expected_result);

    if (txn.pc_before !== exp_pc) begin
      `uvm_error("SB", $sformatf(
        "PC BEFORE MISMATCH | expected=0x%08h got=0x%08h",
        exp_pc, txn.pc_before))
      passed = 1'b0;
    end

    if (txn.reg_write) begin
      if (txn.wb_data !== expected_result) begin
        `uvm_error("SB", $sformatf(
          "RESULT MISMATCH | expected=0x%08h got=0x%08h | rs1=x%0d(0x%08h) rs2=x%0d(0x%08h) rd=x%0d",
          expected_result, txn.wb_data,
          item.rs1, rs1_v,
          item.rs2, rs2_v,
          item.rd))
        passed = 1'b0;
      end
    end

    if (txn.pc_after !== expected_pc) begin
      `uvm_error("SB", $sformatf(
        "PC MISMATCH | expected=0x%08h got=0x%08h",
        expected_pc, txn.pc_after))
      passed = 1'b0;
    end

    if (txn.mem_write)
      check_store(item, txn, passed);

    if (txn.mem_read)
      check_load(item, txn, passed);

    if ((item.rd != 5'd0) && txn.reg_write) begin
      exp_regfile[item.rd] = expected_result;
      reg_known[item.rd]   = 1'b1;
    end

    exp_regfile[0] = 32'h0;
    reg_known[0]   = 1'b1;
    update_pc(expected_pc);

    control_cg.sample(
      item.opcode,
      item.funct3,
      branch_taken,
      pc_kind,
      (item.rs1 == item.rs2),
      passed
    );

    result_cg.sample(
      item.opcode,
      item.funct3,
      item.rd,
      (item.rd == item.rs1),
      (item.rd == item.rs2),
      result_kind,
      passed
    );

    memory_cg.sample(
      mem_kind,
      calc_addr_lsb(item),
      txn.byte_enable,
      passed
    );

    op_detail_cg.sample(
      op_kind,
      passed
    );

    control_path_cg.sample(
      op_kind,
      branch_taken,
      txn.aluop,
      txn.alu_ctrl,
      txn.memtoreg,
      txn.alu_src,
      txn.branch,
      txn.mux_inp,
      txn.wb_u_control,
      txn.flush_fetch,
      passed
    );

    alu_corner_cg.sample(
      op_kind,
      src1_kind,
      src2_kind,
      result_kind,
      addsub_wrap,
      passed
    );

    shift_cg.sample(
      op_kind,
      shamt_kind,
      classify_sign_kind(rs1_v),
      result_sign,
      passed
    );

    compare_cg.sample(
      op_kind,
      signed_rel,
      unsigned_rel,
      result_kind,
      branch_taken,
      passed
    );

    control_flow_cg.sample(
      op_kind,
      branch_taken,
      pc_kind,
      link_rd_kind,
      txn.flush_fetch,
      passed
    );

    wb_src_cg.sample(
      item.opcode,
      wb_src,
      link_rd_kind,
      passed
    );

    load_data_cg.sample(
      op_kind,
      calc_addr_lsb(item),
      load_ext_mode,
      load_piece_sign,
      result_sign,
      passed
    );

    store_data_cg.sample(
      op_kind,
      calc_addr_lsb(item),
      txn.byte_enable,
      store_src_kind,
      passed
    );

    reg_usage_cg.sample(
      item.opcode,
      uses_rs1,
      uses_rs2,
      writes_rd,
      rs1_is_x0,
      rs2_is_x0,
      rd_is_x0,
      dep_kind,
      passed
    );

    if (txn.reg_write && (item.rd != 5'd0)) begin
      prev_rd       = item.rd;
      prev_rd_valid = 1'b1;
    end
    else begin
      prev_rd       = 5'd0;
      prev_rd_valid = 1'b0;
    end

    if (passed) begin
      pass_count++;
      `uvm_info("SB", $sformatf(
        "PASS | op=%07b f3=%03b rd=x%0d | wb=0x%08h pc_after=0x%08h",
        item.opcode, item.funct3, item.rd,
        txn.wb_data, txn.pc_after), UVM_MEDIUM)
    end
    else begin
      fail_count++;
    end
  endfunction

  function logic [31:0] signext12(logic [11:0] imm_bits);
    return {{20{imm_bits[11]}}, imm_bits};
  endfunction

  function bit opcode_uses_rs1(input logic [6:0] opcode);
    return opcode inside {
      7'b0110011,
      7'b0010011,
      7'b0000011,
      7'b0100011,
      7'b1100011,
      7'b1100111
    };
  endfunction

  function bit opcode_uses_rs2(input logic [6:0] opcode);
    return opcode inside {
      7'b0110011,
      7'b0100011,
      7'b1100011
    };
  endfunction

  function bit opcode_writes_rd(input logic [6:0] opcode);
    return opcode inside {
      7'b0110011,
      7'b0010011,
      7'b0000011,
      7'b0110111,
      7'b0010111,
      7'b1101111,
      7'b1100111
    };
  endfunction

  function int unsigned classify_op_kind(cpu_seq_item item);
    case (item.opcode)
      7'b0110011: begin
        case ({item.funct7, item.funct3})
          10'b0000000_000: return OP_ADD;
          10'b0100000_000: return OP_SUB;
          10'b0000000_100: return OP_XOR;
          10'b0000000_110: return OP_OR;
          10'b0000000_111: return OP_AND;
          10'b0000000_001: return OP_SLL;
          10'b0000000_101: return OP_SRL;
          10'b0100000_101: return OP_SRA;
          10'b0000000_010: return OP_SLT;
          10'b0000000_011: return OP_SLTU;
          default:         return OP_NONE;
        endcase
      end

      7'b0010011: begin
        case (item.funct3)
          3'b000: return OP_ADDI;
          3'b100: return OP_XORI;
          3'b110: return OP_ORI;
          3'b111: return OP_ANDI;
          3'b001: return OP_SLLI;
          3'b101: begin
            if (item.imm[11:5] == 7'b0100000)
              return OP_SRAI;
            return OP_SRLI;
          end
          3'b010: return OP_SLTI;
          3'b011: return OP_SLTIU;
          default: return OP_NONE;
        endcase
      end

      7'b0000011: begin
        case (item.funct3)
          3'b000: return OP_LB;
          3'b001: return OP_LH;
          3'b010: return OP_LW;
          3'b100: return OP_LBU;
          3'b101: return OP_LHU;
          default: return OP_NONE;
        endcase
      end

      7'b0100011: begin
        case (item.funct3)
          3'b000: return OP_SB;
          3'b001: return OP_SH;
          3'b010: return OP_SW;
          default: return OP_NONE;
        endcase
      end

      7'b1100011: begin
        case (item.funct3)
          3'b000: return OP_BEQ;
          3'b001: return OP_BNE;
          3'b100: return OP_BLT;
          3'b101: return OP_BGE;
          3'b110: return OP_BLTU;
          3'b111: return OP_BGEU;
          default: return OP_NONE;
        endcase
      end

      7'b0110111: return OP_LUI;
      7'b0010111: return OP_AUIPC;
      7'b1101111: return OP_JAL;
      7'b1100111: return OP_JALR;
      default:    return OP_NONE;
    endcase
  endfunction

  function int unsigned classify_value(input logic [31:0] value);
    if (value == 32'h0000_0000)
      return RES_ZERO;
    if (value == 32'h0000_0001)
      return RES_ONE;
    if (value == 32'hFFFF_FFFF)
      return RES_ALL_ONES;
    if (value == 32'h7FFF_FFFF)
      return RES_MAX_POS;
    if (value == 32'h8000_0000)
      return RES_MIN_NEG;
    if (!value[31])
      return RES_POS_MISC;
    return RES_NEG_MISC;
  endfunction

  function int unsigned classify_sign_kind(input logic [31:0] value);
    if (value == 32'h0000_0000)
      return SIGN_ZERO;
    if (value[31])
      return SIGN_NEG;
    return SIGN_POS;
  endfunction

  function logic [31:0] get_alu_operand_b(cpu_seq_item item,
                                          logic [31:0] rs2_v);
    if (item.opcode == 7'b0110011)
      return rs2_v;

    if (item.opcode == 7'b0010011) begin
      if (item.funct3 inside {3'b001, 3'b101})
        return {27'h0, item.imm[4:0]};
      return signext12(item.imm);
    end

    return rs2_v;
  endfunction

  function int unsigned classify_shamt(cpu_seq_item item,
                                       logic [31:0] rs2_v);
    logic [4:0] shamt;

    if (!(classify_op_kind(item) inside {
      OP_SLL, OP_SRL, OP_SRA, OP_SLLI, OP_SRLI, OP_SRAI
    }))
      return SHAMT_NA;

    if (item.opcode == 7'b0110011)
      shamt = rs2_v[4:0];
    else
      shamt = item.imm[4:0];

    if (shamt == 5'd0)
      return SHAMT_ZERO;
    if (shamt == 5'd1)
      return SHAMT_ONE;
    if (shamt == 5'd31)
      return SHAMT_THIRTY_ONE;
    return SHAMT_MID;
  endfunction

  function int unsigned classify_signed_relation(
    input int unsigned    op_kind,
    input logic [31:0]    rs1_v,
    input logic [31:0]    rs2_v,
    input logic [31:0]    imm_v
  );
    logic signed [31:0] lhs;
    logic signed [31:0] rhs;

    lhs = rs1_v;

    case (op_kind)
      OP_SLT,
      OP_BLT,
      OP_BGE: rhs = rs2_v;
      OP_SLTI: rhs = imm_v;
      default: return REL_NA;
    endcase

    if (lhs < rhs)
      return REL_LT;
    if (lhs > rhs)
      return REL_GT;
    return REL_EQ;
  endfunction

  function int unsigned classify_unsigned_relation(
    input int unsigned    op_kind,
    input logic [31:0]    rs1_v,
    input logic [31:0]    rs2_v,
    input logic [31:0]    imm_v
  );
    logic [31:0] rhs;

    case (op_kind)
      OP_SLTU,
      OP_BLTU,
      OP_BGEU: rhs = rs2_v;
      OP_SLTIU: rhs = imm_v;
      default: return REL_NA;
    endcase

    if (rs1_v < rhs)
      return REL_LT;
    if (rs1_v > rhs)
      return REL_GT;
    return REL_EQ;
  endfunction

  function bit classify_addsub_wrap(
    input int unsigned    op_kind,
    input logic [31:0]    rs1_v,
    input logic [31:0]    rs2_v,
    input logic [31:0]    imm_v,
    input logic [31:0]    result_v
  );
    logic [31:0] rhs_v;

    case (op_kind)
      OP_ADD: begin
        return (~(rs1_v[31] ^ rs2_v[31])) & (result_v[31] ^ rs1_v[31]);
      end
      OP_SUB: begin
        return (rs1_v[31] ^ rs2_v[31]) & (result_v[31] ^ rs1_v[31]);
      end
      OP_ADDI: begin
        rhs_v = imm_v;
        return (~(rs1_v[31] ^ rhs_v[31])) & (result_v[31] ^ rs1_v[31]);
      end
      default: return 1'b0;
    endcase
  endfunction

  function int unsigned classify_wb_source(input retire_txn txn);
    if (!txn.reg_write)
      return WB_NONE;

    case (txn.memtoreg)
      2'b00: return WB_ALU;
      2'b01: return WB_MEM;
      2'b10: begin
        case (txn.wb_u_control)
          2'b00: return WB_LINK;
          2'b01: return WB_LUI;
          2'b10: return WB_AUIPC;
          default: return WB_NONE;
        endcase
      end
      default: return WB_NONE;
    endcase
  endfunction

  function int unsigned classify_link_rd(cpu_seq_item item);
    int unsigned op_kind;

    op_kind = classify_op_kind(item);
    if (!(op_kind inside {OP_JAL, OP_JALR}))
      return LINK_NA;

    if (item.rd == 5'd0)
      return LINK_X0;
    if (item.rd == 5'd1)
      return LINK_X1;
    return LINK_OTHER;
  endfunction

  function int unsigned classify_load_ext_mode(input int unsigned op_kind);
    case (op_kind)
      OP_LB,
      OP_LH:  return LOAD_EXT_SIGNED;
      OP_LBU,
      OP_LHU: return LOAD_EXT_UNSIGNED;
      OP_LW:  return LOAD_EXT_WORD;
      default: return LOAD_EXT_NA;
    endcase
  endfunction

  function int unsigned classify_load_piece_sign(cpu_seq_item item);
    logic [31:0] addr;
    logic [31:0] mem_word;
    logic [7:0]  byte_val;
    logic [15:0] half_val;
    int unsigned op_kind;

    op_kind = classify_op_kind(item);
    if (!(op_kind inside {OP_LB, OP_LH, OP_LBU, OP_LHU}))
      return SIGN_ZERO;

    addr     = get_reg_value(item.rs1, item.rs1_val) + signext12(item.imm);
    mem_word = get_mem_word({addr[31:2], 2'b00});

    case (addr[1:0])
      2'b00: byte_val = mem_word[7:0];
      2'b01: byte_val = mem_word[15:8];
      2'b10: byte_val = mem_word[23:16];
      default: byte_val = mem_word[31:24];
    endcase

    half_val = addr[1] ? mem_word[31:16] : mem_word[15:0];

    if (op_kind inside {OP_LB, OP_LBU})
      return byte_val[7] ? SIGN_NEG : SIGN_POS;
    return half_val[15] ? SIGN_NEG : SIGN_POS;
  endfunction

  function int unsigned classify_dep_kind(cpu_seq_item item);
    bit rs1_dep;
    bit rs2_dep;

    rs1_dep = prev_rd_valid && opcode_uses_rs1(item.opcode) && (item.rs1 == prev_rd);
    rs2_dep = prev_rd_valid && opcode_uses_rs2(item.opcode) && (item.rs2 == prev_rd);

    case ({rs1_dep, rs2_dep})
      2'b10: return DEP_RS1;
      2'b01: return DEP_RS2;
      2'b11: return DEP_BOTH;
      default: return DEP_NONE;
    endcase
  endfunction

  function logic [31:0] predict_result(cpu_seq_item item);
    logic [31:0]        rs1;
    logic [31:0]        rs2;
    logic [31:0]        imm;
    logic [31:0]        imm_u;
    logic [31:0]        addr;
    logic [31:0]        memdata;
    logic [31:0]        aligned_addr;
    logic signed [31:0] rs1_s;
    logic signed [31:0] rs2_s;
    logic signed [31:0] imm_s;

    rs1          = get_reg_value(item.rs1, item.rs1_val);
    rs2          = get_reg_value(item.rs2, item.rs2_val);
    imm          = {{20{item.imm[11]}}, item.imm};
    imm_u        = {item.imm_u, 12'h0};
    rs1_s        = rs1;
    rs2_s        = rs2;
    imm_s        = imm;

    case (item.opcode)
      7'b0110011: begin
        case ({item.funct7, item.funct3})
          10'b0000000_000: return rs1 + rs2;
          10'b0100000_000: return rs1 - rs2;
          10'b0000000_111: return rs1 & rs2;
          10'b0000000_110: return rs1 | rs2;
          10'b0000000_100: return rs1 ^ rs2;
          10'b0000000_001: return rs1 << rs2[4:0];
          10'b0000000_101: return rs1 >> rs2[4:0];
          10'b0100000_101: return rs1_s >>> rs2[4:0];
          10'b0000000_010: return (rs1_s < rs2_s) ? 32'h1 : 32'h0;
          10'b0000000_011: return (rs1   < rs2)   ? 32'h1 : 32'h0;
          default: begin
            `uvm_error("SB", "Unknown R-type encoding")
            return 32'hDEAD_BEEF;
          end
        endcase
      end

      7'b0010011: begin
        case (item.funct3)
          3'b000: return rs1 + imm;
          3'b111: return rs1 & imm;
          3'b110: return rs1 | imm;
          3'b100: return rs1 ^ imm;
          3'b010: return (rs1_s < imm_s) ? 32'h1 : 32'h0;
          3'b011: return (rs1   < imm)   ? 32'h1 : 32'h0;
          3'b001: return rs1 << imm[4:0];
          3'b101: begin
            if (item.funct7 == 7'b0100000)
              return rs1_s >>> imm[4:0];
            return rs1 >> imm[4:0];
          end
          default: begin
            `uvm_error("SB", "Unknown I-type encoding")
            return 32'hDEAD_BEEF;
          end
        endcase
      end

      7'b0000011: begin
        addr         = rs1 + imm;
        aligned_addr = {addr[31:2], 2'b00};
        memdata      = get_mem_word(aligned_addr);
        case (item.funct3)
          3'b010: return memdata;
          3'b001: return load_half_result(memdata, addr[1], 1'b1);
          3'b000: return load_byte_result(memdata, addr[1:0], 1'b1);
          3'b101: return load_half_result(memdata, addr[1], 1'b0);
          3'b100: return load_byte_result(memdata, addr[1:0], 1'b0);
          default: begin
            `uvm_error("SB", "Unknown load funct3")
            return 32'hDEAD_BEEF;
          end
        endcase
      end

      7'b0100011: return 32'h0;
      7'b1100011: return 32'h0;
      7'b0110111: return imm_u;
      7'b0010111: return exp_pc + imm_u;
      7'b1101111: return exp_pc + 32'h4;
      7'b1100111: return exp_pc + 32'h4;

      default: begin
        `uvm_error("SB", $sformatf("Unknown opcode 0x%02h", item.opcode))
        return 32'hDEAD_BEEF;
      end
    endcase
  endfunction

  function logic [31:0] predict_pc(cpu_seq_item item);
    logic [31:0]        imm_b;
    logic [31:0]        imm_i;
    logic [31:0]        imm_j;
    logic [31:0]        rs1;
    logic [31:0]        rs2;
    logic signed [31:0] rs1_s;
    logic signed [31:0] rs2_s;
    bit                 taken;

    rs1   = get_reg_value(item.rs1, item.rs1_val);
    rs2   = get_reg_value(item.rs2, item.rs2_val);
    rs1_s = rs1;
    rs2_s = rs2;
    taken = 1'b0;

    imm_i = {{20{item.imm[11]}}, item.imm};
    imm_b = {{19{item.imm[11]}},
              item.imm[11], item.imm[10],
              item.imm[9:4], item.imm[3:0],
              1'b0};
    imm_j = {{11{item.imm[11]}},
              item.imm[11], item.imm_u[7:0],
              item.imm[0], item.imm[10:1], 1'b0};

    case (item.opcode)
      7'b0110011,
      7'b0010011,
      7'b0000011,
      7'b0100011,
      7'b0110111,
      7'b0010111:
        return exp_pc + 32'h4;

      7'b1100011: begin
        case (item.funct3)
          3'b000: taken = (rs1 == rs2);
          3'b001: taken = (rs1 != rs2);
          3'b100: taken = (rs1_s < rs2_s);
          3'b101: taken = (rs1_s >= rs2_s);
          3'b110: taken = (rs1 < rs2);
          3'b111: taken = (rs1 >= rs2);
          default: taken = 1'b0;
        endcase
        return taken ? (exp_pc + imm_b) : (exp_pc + 32'h4);
      end

      7'b1101111:
        return exp_pc + imm_j;

      7'b1100111:
        return rs1 + imm_i;

      default:
        return exp_pc + 32'h4;
    endcase
  endfunction

  function void check_store(cpu_seq_item item,
                            retire_txn   txn,
                            ref bit      passed);
    logic [31:0] expected_addr;
    logic [31:0] aligned_addr;
    logic [3:0]  expected_be;

    expected_addr = get_reg_value(item.rs1, item.rs1_val) +
                    {{20{item.imm[11]}}, item.imm};
    aligned_addr  = {expected_addr[31:2], 2'b00};
    expected_be   = 4'b0000;

    case (item.funct3)
      3'b010: expected_be = 4'b1111;
      3'b001: expected_be = expected_addr[1] ? 4'b1100 : 4'b0011;
      3'b000: begin
        case (expected_addr[1:0])
          2'b00: expected_be = 4'b0001;
          2'b01: expected_be = 4'b0010;
          2'b10: expected_be = 4'b0100;
          default: expected_be = 4'b1000;
        endcase
      end
      default: expected_be = 4'b0000;
    endcase

    if (txn.dmem_addr !== aligned_addr) begin
      `uvm_error("SB", $sformatf(
        "STORE ADDR MISMATCH | expected=0x%08h got=0x%08h",
        aligned_addr, txn.dmem_addr))
      passed = 1'b0;
    end

    if (txn.byte_enable !== expected_be) begin
      `uvm_error("SB", $sformatf(
        "BYTE ENABLE MISMATCH | expected=%04b got=%04b",
        expected_be, txn.byte_enable))
      passed = 1'b0;
    end

    if (passed)
      update_exp_memory(aligned_addr, txn.byte_enable, txn.dmem_wdata);
  endfunction

  function void check_load(cpu_seq_item item,
                           retire_txn   txn,
                           ref bit      passed);
    logic [31:0] expected_addr;
    logic [31:0] aligned_addr;

    expected_addr = get_reg_value(item.rs1, item.rs1_val) +
                    {{20{item.imm[11]}}, item.imm};
    aligned_addr  = {expected_addr[31:2], 2'b00};

    if (txn.dmem_addr !== aligned_addr) begin
      `uvm_error("SB", $sformatf(
        "LOAD ADDR MISMATCH | expected=0x%08h got=0x%08h",
        aligned_addr, txn.dmem_addr))
      passed = 1'b0;
    end
  endfunction

  function logic [31:0] get_reg_value(input logic [4:0]  reg_idx,
                                      input logic [31:0] fallback);
    if (reg_idx == 5'd0)
      return 32'h0;
    if (reg_known[reg_idx])
      return exp_regfile[reg_idx];
    return fallback;
  endfunction

  function int unsigned classify_result(input logic [6:0]  opcode,
                                        input logic [31:0] result);
    if (!(opcode inside {
      7'b0110011,
      7'b0010011,
      7'b0000011,
      7'b0110111,
      7'b0010111,
      7'b1101111,
      7'b1100111
    }))
      return RES_UNUSED;

    if (result == 32'h0000_0000)
      return RES_ZERO;
    if (result == 32'h0000_0001)
      return RES_ONE;
    if (result == 32'hFFFF_FFFF)
      return RES_ALL_ONES;
    if (result == 32'h7FFF_FFFF)
      return RES_MAX_POS;
    if (result == 32'h8000_0000)
      return RES_MIN_NEG;
    if (!result[31])
      return RES_POS_MISC;
    return RES_NEG_MISC;
  endfunction

  function int unsigned classify_mem_kind(input logic [6:0] opcode,
                                          input logic [2:0] funct3);
    if (opcode == 7'b0000011) begin
      case (funct3)
        3'b000: return MEM_LB;
        3'b001: return MEM_LH;
        3'b010: return MEM_LW;
        3'b100: return MEM_LBU;
        3'b101: return MEM_LHU;
        default: return MEM_NONE;
      endcase
    end

    if (opcode == 7'b0100011) begin
      case (funct3)
        3'b000: return MEM_SB;
        3'b001: return MEM_SH;
        3'b010: return MEM_SW;
        default: return MEM_NONE;
      endcase
    end

    return MEM_NONE;
  endfunction

  function int unsigned classify_pc_kind(input logic [6:0]  opcode,
                                         input logic [31:0] pc_before,
                                         input logic [31:0] pc_after);
    logic signed [31:0] delta;

    delta = pc_after - pc_before;

    if (opcode == 7'b1100111)
      return PC_REG_JUMP;
    if (delta == 32'sd4)
      return PC_SEQ;
    if (delta < 32'sd0)
      return PC_BACKWARD;
    if (delta <= 32'sd16)
      return PC_FWD_SHORT;
    return PC_FWD_LONG;
  endfunction

  function logic [1:0] calc_addr_lsb(cpu_seq_item item);
    logic [31:0] eff_addr;

    eff_addr = get_reg_value(item.rs1, item.rs1_val) +
               {{20{item.imm[11]}}, item.imm};
    return eff_addr[1:0];
  endfunction

  function logic [7:0] get_mem_byte(logic [31:0] addr);
    if (exp_dmem.exists(addr))
      return exp_dmem[addr];
    return 8'h00;
  endfunction

  function logic [31:0] get_mem_word(logic [31:0] aligned_addr);
    return {
      get_mem_byte(aligned_addr + 32'd3),
      get_mem_byte(aligned_addr + 32'd2),
      get_mem_byte(aligned_addr + 32'd1),
      get_mem_byte(aligned_addr + 32'd0)
    };
  endfunction

  function logic [31:0] load_byte_result(logic [31:0] memdata,
                                         logic [1:0]  addr_lsb,
                                         bit          sign_extend);
    logic [7:0] byte_val;

    case (addr_lsb)
      2'b00: byte_val = memdata[7:0];
      2'b01: byte_val = memdata[15:8];
      2'b10: byte_val = memdata[23:16];
      default: byte_val = memdata[31:24];
    endcase

    if (sign_extend)
      return {{24{byte_val[7]}}, byte_val};
    return {24'h0, byte_val};
  endfunction

  function logic [31:0] load_half_result(logic [31:0] memdata,
                                         logic        addr_bit1,
                                         bit          sign_extend);
    logic [15:0] half_val;

    half_val = addr_bit1 ? memdata[31:16] : memdata[15:0];

    if (sign_extend)
      return {{16{half_val[15]}}, half_val};
    return {16'h0, half_val};
  endfunction

  function void update_exp_memory(logic [31:0] aligned_addr,
                                  logic [3:0]  byte_enable,
                                  logic [31:0] mem_write_data);
    if (byte_enable[0])
      exp_dmem[aligned_addr + 32'd0] = mem_write_data[7:0];
    if (byte_enable[1])
      exp_dmem[aligned_addr + 32'd1] = mem_write_data[15:8];
    if (byte_enable[2])
      exp_dmem[aligned_addr + 32'd2] = mem_write_data[23:16];
    if (byte_enable[3])
      exp_dmem[aligned_addr + 32'd3] = mem_write_data[31:24];
  endfunction

  function void update_pc(logic [31:0] next_pc);
    exp_pc = next_pc;
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf(
      "\n---------------------------------\n  RESULTS: %0d PASS / %0d FAIL\n---------------------------------",
      pass_count, fail_count), UVM_NONE)

    `uvm_info("COV", $sformatf(
      "Control coverage: %0.2f%% | Result coverage: %0.2f%% | Memory coverage: %0.2f%%",
      control_cg.get_inst_coverage(),
      result_cg.get_inst_coverage(),
      memory_cg.get_inst_coverage()), UVM_NONE)

    if (fail_count > 0)
      `uvm_fatal("SB", "TEST FAILED - scoreboard mismatches detected")
  endfunction
endclass
