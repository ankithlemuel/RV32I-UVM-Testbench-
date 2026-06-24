// cpu_seq_item.sv
class cpu_seq_item extends uvm_sequence_item;
  `uvm_object_utils(cpu_seq_item)

  // ── Randomizable instruction fields ─────────────────────
  rand logic [6:0]  opcode;
  rand logic [4:0]  rs1, rs2, rd;
  rand logic [11:0] imm;      // I-type / S-type / B-type immediate
  rand logic [19:0] imm_u;    // U-type immediate (LUI, AUIPC)
  rand logic [2:0]  funct3;
  rand logic [6:0]  funct7;

  // ── Operand values captured by driver after loading ──────
  // Driver reads these from the regfile backdoor path
  // and fills them in so the scoreboard can predict results
  // without touching the DUT again
  logic [31:0] rs1_val;
  logic [31:0] rs2_val;
  logic [31:0] load_addr;   // for LW: effective address = rs1_val + imm

  // ── Instruction category (set by constraint or directed) ─
  typedef enum logic [3:0] {
    ALU_R,    // ADD, SUB, AND, OR, XOR, SLL, SRL, SRA
    ALU_I,    // ADDI, ANDI, ORI, XORI, SLTI
    LOAD,     // LW, LH, LB, LHU, LBU
    STORE,    // SW, SH, SB
    BRANCH,   // BEQ, BNE, BLT, BGE, BLTU, BGEU
    LUI,
    AUIPC,
    JAL,
    JALR
  } instr_type_e;

  rand instr_type_e instr_type;

  // ── Base constraints ─────────────────────────────────────

  // opcode must match declared instruction type
  constraint c_opcode_match {
    (instr_type == ALU_R)  -> opcode == 7'b0110011;
    (instr_type == ALU_I)  -> opcode == 7'b0010011;
    (instr_type == LOAD)   -> opcode == 7'b0000011;
    (instr_type == STORE)  -> opcode == 7'b0100011;
    (instr_type == BRANCH) -> opcode == 7'b1100011;
    (instr_type == LUI)    -> opcode == 7'b0110111;
    (instr_type == AUIPC)  -> opcode == 7'b0010111;
    (instr_type == JAL)    -> opcode == 7'b1101111;
    (instr_type == JALR)   -> opcode == 7'b1100111;
  }

  // rd should never be x0 for instructions that write results
  // (writing to x0 is legal but useless — cover it separately)
  constraint c_rd_nonzero {
    (instr_type inside {ALU_R, ALU_I, LOAD, LUI, AUIPC, JAL, JALR}) ->
      rd inside {[1:31]};
  }

  // rs1/rs2 can be any register including x0
  constraint c_rs_valid {
    rs1 inside {[0:31]};
    rs2 inside {[0:31]};
  }

  // Valid funct3/funct7 combinations for R-type ALU
  constraint c_alu_r_encoding {
    if (instr_type == ALU_R) {
      funct3 inside {3'b000,   // ADD/SUB
                     3'b111,   // AND
                     3'b110,   // OR
                     3'b100,   // XOR
                     3'b001,   // SLL
                     3'b101,   // SRL/SRA
                     3'b010,   // SLT
                     3'b011};  // SLTU
      // funct7 only differs for SUB (3'b000) and SRA (3'b101)
      if (funct3 == 3'b000 || funct3 == 3'b101)
        funct7 inside {7'b0000000, 7'b0100000};
      else
        funct7 == 7'b0000000;
    }
  }

  // Valid funct3 for I-type ALU
  constraint c_alu_i_encoding {
    if (instr_type == ALU_I) {
      funct3 inside {3'b000,   // ADDI
                     3'b111,   // ANDI
                     3'b110,   // ORI
                     3'b100,   // XORI
                     3'b010,   // SLTI
                     3'b011};  // SLTIU
    }
  }

  // Valid funct3 for loads
  constraint c_load_encoding {
    if (instr_type == LOAD) {
      funct3 inside {3'b010,   // LW
                     3'b001,   // LH
                     3'b000,   // LB
                     3'b101,   // LHU
                     3'b100};  // LBU
    }
  }

  // Valid funct3 for stores
  constraint c_store_encoding {
    if (instr_type == STORE) {
      funct3 inside {3'b010,   // SW
                     3'b001,   // SH
                     3'b000};  // SB
    }
  }

  // Valid funct3 for branches
  constraint c_branch_encoding {
    if (instr_type == BRANCH) {
      funct3 inside {3'b000,   // BEQ
                     3'b001,   // BNE
                     3'b100,   // BLT
                     3'b101,   // BGE
                     3'b110,   // BLTU
                     3'b111};  // BGEU
    }
  }

  // Keep immediates word-aligned for LW/SW to avoid
  // misaligned access exceptions your core may not handle
  constraint c_mem_align {
    if (instr_type inside {LOAD, STORE})
      imm[1:0] == 2'b00;
  }

  // Keep branch offsets small and forward-only for now
  // (prevents jumping out of loaded instruction range)
  constraint c_branch_safe {
    if (instr_type == BRANCH) {
      imm[11] == 1'b0;         // positive offset only (forward branch)
      imm[10:2] == 9'b0;       // small offset: +4 or +8
      imm[1] == 1'b0;          // word aligned
    }
  }



  // Constrain operand values to fit in 12-bit signed immediate
// so the ADDI setup instructions can load them correctly
constraint c_operand_range {
  rs1_val inside {[32'h00000000 : 32'h000007FF],
                  [32'hFFFFF800 : 32'hFFFFFFFF]};
  rs2_val inside {[32'h00000000 : 32'h000007FF],
                  [32'hFFFFF800 : 32'hFFFFFFFF]};
}

  constraint c_x0_operands {
    (rs1 == 5'd0) -> rs1_val == 32'h0;
    (rs2 == 5'd0) -> rs2_val == 32'h0;
  }

  constraint c_same_source_value {
    (rs1 == rs2) -> rs1_val == rs2_val;
  }

  // ── Utility functions ────────────────────────────────────

  // Assemble the 32-bit instruction word from fields
  // Called by the driver when writing to IMEM
  function logic [31:0] to_instr();
    case (opcode)
      7'b0110011: // R-type
        return {funct7, rs2, rs1, funct3, rd, opcode};

      7'b0010011: // I-type ALU
        return {imm[11:0], rs1, funct3, rd, opcode};

      7'b0000011: // Load
        return {imm[11:0], rs1, funct3, rd, opcode};

      7'b1100111: // JALR
        return {imm[11:0], rs1, funct3, rd, opcode};

      7'b0100011: // Store — imm split across [11:5] and [4:0]
        return {imm[11:5], rs2, rs1, funct3, imm[4:0], opcode};

      7'b1100011: // Branch — imm split per RISC-V spec
        return {imm[11], imm[9:4], rs2, rs1, funct3,
                imm[3:0], imm[10], opcode};

      7'b0110111, // LUI
      7'b0010111: // AUIPC
        return {imm_u, rd, opcode};

      7'b1101111: // JAL — imm[20|10:1|11|19:12]
        return {imm[11], imm[10:1], imm[0], imm_u[7:0], rd, opcode};

      default:
        return 32'h0000_0013; // NOP — safe fallback
    endcase
  endfunction

  function void copy_from(cpu_seq_item rhs);
    opcode     = rhs.opcode;
    rs1        = rhs.rs1;
    rs2        = rhs.rs2;
    rd         = rhs.rd;
    imm        = rhs.imm;
    imm_u      = rhs.imm_u;
    funct3     = rhs.funct3;
    funct7     = rhs.funct7;
    rs1_val    = rhs.rs1_val;
    rs2_val    = rhs.rs2_val;
    load_addr  = rhs.load_addr;
    instr_type = rhs.instr_type;
  endfunction

  function cpu_seq_item duplicate(string name = "");
    cpu_seq_item item_copy;
    string       copy_name;

    copy_name = (name == "") ? {get_name(), "_copy"} : name;
    item_copy = cpu_seq_item::type_id::create(copy_name);
    item_copy.copy_from(this);
    return item_copy;
  endfunction

  function string convert2string();
    return $sformatf(
      "type=%-6s op=%07b f3=%03b f7=%07b rs1=x%02d rs2=x%02d rd=x%02d imm=%0d | rs1_val=%08h rs2_val=%08h",
      instr_type.name(), opcode, funct3, funct7,
      rs1, rs2, rd, $signed(imm),
      rs1_val, rs2_val
    );
  endfunction

  function new(string name = "cpu_seq_item");
    super.new(name);
  endfunction

endclass
