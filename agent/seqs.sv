class cpu_program_seq_base extends uvm_sequence #(cpu_program_item);
  cpu_program_item prog_item;
  logic [31:0]    reg_model[32];
  logic [7:0]     mem_model[int unsigned];
  int unsigned    instr_count;

  function new(string name = "cpu_program_seq_base");
    super.new(name);
  endfunction

  task begin_program(string name = "prog_item", bit auto_setup = 1'b1);
    int idx;

    prog_item = cpu_program_item::type_id::create(name);
    prog_item.auto_setup = auto_setup;
    instr_count = 0;

    for (idx = 0; idx < 32; idx++)
      reg_model[idx] = 32'h0;
    mem_model.delete();

    start_item(prog_item);
  endtask

  task end_program();
    finish_item(prog_item);
  endtask

  function void seed_reg(int unsigned reg_idx, logic [31:0] value);
    if (reg_idx != 0)
      reg_model[reg_idx] = value;
  endfunction

  function cpu_seq_item new_instr(string prefix);
    cpu_seq_item item;
    string       item_name;

    item_name = $sformatf("%s_%0d", prefix, instr_count);
    instr_count++;
    item = cpu_seq_item::type_id::create(item_name);
    return item;
  endfunction

  function logic [31:0] signext12(logic [11:0] imm_bits);
    return {{20{imm_bits[11]}}, imm_bits};
  endfunction

  function logic [11:0] encode_branch_imm(int byte_offset);
    int signed half_offset;

    if (byte_offset[1:0] != 2'b00) begin
      `uvm_fatal("SEQ", $sformatf(
        "Branch offset %0d must be word aligned for this core",
        byte_offset))
    end

    if ((byte_offset < -4096) || (byte_offset > 4092)) begin
      `uvm_fatal("SEQ", $sformatf(
        "Branch offset %0d is outside supported 13-bit branch range",
        byte_offset))
    end

    half_offset = byte_offset >>> 1;
    return half_offset[11:0];
  endfunction

  function logic [31:0] rtype_result(logic [6:0] funct7,
                                     logic [2:0] funct3,
                                     logic [31:0] rs1_v,
                                     logic [31:0] rs2_v);
    logic signed [31:0] rs1_s;
    logic signed [31:0] rs2_s;

    rs1_s = rs1_v;
    rs2_s = rs2_v;

    case ({funct7, funct3})
      10'b0000000_000: return rs1_v + rs2_v;
      10'b0100000_000: return rs1_v - rs2_v;
      10'b0000000_100: return rs1_v ^ rs2_v;
      10'b0000000_110: return rs1_v | rs2_v;
      10'b0000000_111: return rs1_v & rs2_v;
      10'b0000000_001: return rs1_v << rs2_v[4:0];
      10'b0000000_101: return rs1_v >> rs2_v[4:0];
      10'b0100000_101: return rs1_s >>> rs2_v[4:0];
      10'b0000000_010: return (rs1_s < rs2_s) ? 32'h1 : 32'h0;
      10'b0000000_011: return (rs1_v < rs2_v) ? 32'h1 : 32'h0;
      default:         return 32'hDEAD_BEEF;
    endcase
  endfunction

  function logic [31:0] itype_result(logic [6:0] funct7,
                                     logic [2:0] funct3,
                                     logic [31:0] rs1_v,
                                     logic [11:0] imm_bits);
    logic [31:0]        imm_v;
    logic signed [31:0] rs1_s;
    logic signed [31:0] imm_s;

    imm_v = signext12(imm_bits);
    rs1_s = rs1_v;
    imm_s = imm_v;

    case (funct3)
      3'b000: return rs1_v + imm_v;
      3'b100: return rs1_v ^ imm_v;
      3'b110: return rs1_v | imm_v;
      3'b111: return rs1_v & imm_v;
      3'b010: return (rs1_s < imm_s) ? 32'h1 : 32'h0;
      3'b011: return (rs1_v < imm_v) ? 32'h1 : 32'h0;
      3'b001: return rs1_v << imm_bits[4:0];
      3'b101: begin
        if (funct7 == 7'b0100000)
          return rs1_s >>> imm_bits[4:0];
        return rs1_v >> imm_bits[4:0];
      end
      default: return 32'hDEAD_BEEF;
    endcase
  endfunction

  function logic [7:0] get_mem_byte(int unsigned addr);
    if (mem_model.exists(addr))
      return mem_model[addr];
    return 8'h00;
  endfunction

  function logic [31:0] get_mem_word(int unsigned aligned_addr);
    return {
      get_mem_byte(aligned_addr + 3),
      get_mem_byte(aligned_addr + 2),
      get_mem_byte(aligned_addr + 1),
      get_mem_byte(aligned_addr + 0)
    };
  endfunction

  function logic [31:0] load_result(logic [2:0] funct3, int unsigned addr);
    logic [31:0] mem_word;
    logic [7:0]  byte_val;
    logic [15:0] half_val;

    mem_word = get_mem_word({addr[31:2], 2'b00});

    case (addr[1:0])
      2'b00: byte_val = mem_word[7:0];
      2'b01: byte_val = mem_word[15:8];
      2'b10: byte_val = mem_word[23:16];
      default: byte_val = mem_word[31:24];
    endcase

    half_val = addr[1] ? mem_word[31:16] : mem_word[15:0];

    case (funct3)
      3'b000: return {{24{byte_val[7]}}, byte_val};
      3'b001: return {{16{half_val[15]}}, half_val};
      3'b010: return mem_word;
      3'b100: return {24'h0, byte_val};
      3'b101: return {16'h0, half_val};
      default: return 32'hDEAD_BEEF;
    endcase
  endfunction

  function void update_mem_store(logic [2:0] funct3,
                                 int unsigned addr,
                                 logic [31:0] store_data);
    int unsigned aligned_addr;

    aligned_addr = {addr[31:2], 2'b00};

    case (funct3)
      3'b000: begin
        case (addr[1:0])
          2'b00: mem_model[aligned_addr + 0] = store_data[7:0];
          2'b01: mem_model[aligned_addr + 1] = store_data[7:0];
          2'b10: mem_model[aligned_addr + 2] = store_data[7:0];
          default: mem_model[aligned_addr + 3] = store_data[7:0];
        endcase
      end
      3'b001: begin
        if (addr[1] == 1'b0) begin
          mem_model[aligned_addr + 0] = store_data[7:0];
          mem_model[aligned_addr + 1] = store_data[15:8];
        end
        else begin
          mem_model[aligned_addr + 2] = store_data[7:0];
          mem_model[aligned_addr + 3] = store_data[15:8];
        end
      end
      3'b010: begin
        mem_model[aligned_addr + 0] = store_data[7:0];
        mem_model[aligned_addr + 1] = store_data[15:8];
        mem_model[aligned_addr + 2] = store_data[23:16];
        mem_model[aligned_addr + 3] = store_data[31:24];
      end
      default: begin
      end
    endcase
  endfunction

  task append_rtype(string name,
                    logic [6:0] funct7,
                    logic [2:0] funct3,
                    int unsigned rs1,
                    int unsigned rs2,
                    int unsigned rd);
    cpu_seq_item item;
    logic [31:0] result;

    item = new_instr(name);
    item.instr_type = cpu_seq_item::ALU_R;
    item.opcode     = 7'b0110011;
    item.funct7     = funct7;
    item.funct3     = funct3;
    item.rs1        = rs1[4:0];
    item.rs2        = rs2[4:0];
    item.rd         = rd[4:0];
    item.imm        = '0;
    item.imm_u      = '0;
    item.rs1_val    = reg_model[rs1];
    item.rs2_val    = reg_model[rs2];

    prog_item.add_instr(item);

    result = rtype_result(funct7, funct3, item.rs1_val, item.rs2_val);
    if (rd != 0)
      reg_model[rd] = result;
  endtask

  task append_itype_alu(string name,
                        logic [2:0] funct3,
                        int unsigned rd,
                        int unsigned rs1,
                        int imm_value);
    cpu_seq_item item;
    logic [11:0] imm_bits;
    logic [31:0] result;

    imm_bits = imm_value[11:0];
    item = new_instr(name);
    item.instr_type = cpu_seq_item::ALU_I;
    item.opcode     = 7'b0010011;
    item.funct7     = 7'b0000000;
    item.funct3     = funct3;
    item.rs1        = rs1[4:0];
    item.rs2        = 5'd0;
    item.rd         = rd[4:0];
    item.imm        = imm_bits;
    item.imm_u      = '0;
    item.rs1_val    = reg_model[rs1];
    item.rs2_val    = 32'h0;

    prog_item.add_instr(item);

    result = itype_result(item.funct7, funct3, item.rs1_val, imm_bits);
    if (rd != 0)
      reg_model[rd] = result;
  endtask

  task append_shift_imm(string name,
                        logic [2:0] funct3,
                        logic [6:0] funct7,
                        int unsigned rd,
                        int unsigned rs1,
                        int unsigned shamt);
    cpu_seq_item item;
    logic [11:0] imm_bits;
    logic [31:0] result;

    imm_bits = {funct7, shamt[4:0]};
    item = new_instr(name);
    item.instr_type = cpu_seq_item::ALU_I;
    item.opcode     = 7'b0010011;
    item.funct7     = funct7;
    item.funct3     = funct3;
    item.rs1        = rs1[4:0];
    item.rs2        = 5'd0;
    item.rd         = rd[4:0];
    item.imm        = imm_bits;
    item.imm_u      = '0;
    item.rs1_val    = reg_model[rs1];
    item.rs2_val    = 32'h0;

    prog_item.add_instr(item);

    result = itype_result(funct7, funct3, item.rs1_val, imm_bits);
    if (rd != 0)
      reg_model[rd] = result;
  endtask

  task append_store(string name,
                    logic [2:0] funct3,
                    int unsigned rs1,
                    int unsigned rs2,
                    int imm_value);
    cpu_seq_item item;
    logic [11:0] imm_bits;
    int unsigned addr;

    imm_bits = imm_value[11:0];
    item = new_instr(name);
    item.instr_type = cpu_seq_item::STORE;
    item.opcode     = 7'b0100011;
    item.funct7     = 7'b0000000;
    item.funct3     = funct3;
    item.rs1        = rs1[4:0];
    item.rs2        = rs2[4:0];
    item.rd         = 5'd0;
    item.imm        = imm_bits;
    item.imm_u      = '0;
    item.rs1_val    = reg_model[rs1];
    item.rs2_val    = reg_model[rs2];

    prog_item.add_instr(item);

    addr = item.rs1_val + signext12(imm_bits);
    update_mem_store(funct3, addr, item.rs2_val);
  endtask

  task append_load(string name,
                   logic [2:0] funct3,
                   int unsigned rd,
                   int unsigned rs1,
                   int imm_value);
    cpu_seq_item item;
    logic [11:0] imm_bits;
    int unsigned addr;
    logic [31:0] result;

    imm_bits = imm_value[11:0];
    item = new_instr(name);
    item.instr_type = cpu_seq_item::LOAD;
    item.opcode     = 7'b0000011;
    item.funct7     = 7'b0000000;
    item.funct3     = funct3;
    item.rs1        = rs1[4:0];
    item.rs2        = 5'd0;
    item.rd         = rd[4:0];
    item.imm        = imm_bits;
    item.imm_u      = '0;
    item.rs1_val    = reg_model[rs1];
    item.rs2_val    = 32'h0;

    prog_item.add_instr(item);

    addr = item.rs1_val + signext12(imm_bits);
    result = load_result(funct3, addr);
    if (rd != 0)
      reg_model[rd] = result;
  endtask

  task append_branch(string name,
                     logic [2:0] funct3,
                     int unsigned rs1,
                     int unsigned rs2,
                     int byte_offset);
    cpu_seq_item item;

    item = new_instr(name);
    item.instr_type = cpu_seq_item::BRANCH;
    item.opcode     = 7'b1100011;
    item.funct7     = 7'b0000000;
    item.funct3     = funct3;
    item.rs1        = rs1[4:0];
    item.rs2        = rs2[4:0];
    item.rd         = 5'd0;
    item.imm        = encode_branch_imm(byte_offset);
    item.imm_u      = '0;
    item.rs1_val    = reg_model[rs1];
    item.rs2_val    = reg_model[rs2];

    prog_item.add_instr(item);
  endtask

  task encode_jal_imm(input int byte_offset,
                      output logic [11:0] imm_bits,
                      output logic [19:0] imm_u_bits);
    int signed half_offset;

    imm_bits  = '0;
    imm_u_bits = '0;

    if (byte_offset[1:0] != 2'b00) begin
      `uvm_fatal("SEQ", $sformatf(
        "JAL offset %0d must be word aligned for this core",
        byte_offset))
    end

    if ((byte_offset < -1048576) || (byte_offset > 1048572)) begin
      `uvm_fatal("SEQ", $sformatf(
        "JAL offset %0d is outside supported 21-bit jump range",
        byte_offset))
    end

    half_offset   = byte_offset >>> 1;
    imm_bits[11]  = half_offset[19];
    imm_bits[10:1] = half_offset[9:0];
    imm_bits[0]    = half_offset[10];
    imm_u_bits[7:0] = half_offset[18:11];
  endtask

  task append_lui(string name,
                  int unsigned rd,
                  logic [19:0] imm_u_value);
    cpu_seq_item item;

    item = new_instr(name);
    item.instr_type = cpu_seq_item::LUI;
    item.opcode     = 7'b0110111;
    item.funct7     = 7'b0000000;
    item.funct3     = 3'b000;
    item.rs1        = 5'd0;
    item.rs2        = 5'd0;
    item.rd         = rd[4:0];
    item.imm        = '0;
    item.imm_u      = imm_u_value;
    item.rs1_val    = 32'h0;
    item.rs2_val    = 32'h0;

    prog_item.add_instr(item);

    if (rd != 0)
      reg_model[rd] = {imm_u_value, 12'h0};
  endtask

  task append_auipc(string name,
                    int unsigned rd,
                    logic [19:0] imm_u_value);
    cpu_seq_item item;
    logic [31:0] item_pc;

    item_pc = instr_count * 4;
    item    = new_instr(name);
    item.instr_type = cpu_seq_item::AUIPC;
    item.opcode     = 7'b0010111;
    item.funct7     = 7'b0000000;
    item.funct3     = 3'b000;
    item.rs1        = 5'd0;
    item.rs2        = 5'd0;
    item.rd         = rd[4:0];
    item.imm        = '0;
    item.imm_u      = imm_u_value;
    item.rs1_val    = 32'h0;
    item.rs2_val    = 32'h0;

    prog_item.add_instr(item);

    if (rd != 0)
      reg_model[rd] = item_pc + {imm_u_value, 12'h0};
  endtask

  task append_jal(string name,
                  int unsigned rd,
                  int byte_offset);
    cpu_seq_item item;
    logic [31:0] item_pc;
    logic [11:0] imm_bits;
    logic [19:0] imm_u_bits;

    item_pc = instr_count * 4;
    encode_jal_imm(byte_offset, imm_bits, imm_u_bits);

    item = new_instr(name);
    item.instr_type = cpu_seq_item::JAL;
    item.opcode     = 7'b1101111;
    item.funct7     = 7'b0000000;
    item.funct3     = 3'b000;
    item.rs1        = 5'd0;
    item.rs2        = 5'd0;
    item.rd         = rd[4:0];
    item.imm        = imm_bits;
    item.imm_u      = imm_u_bits;
    item.rs1_val    = 32'h0;
    item.rs2_val    = 32'h0;

    prog_item.add_instr(item);

    if (rd != 0)
      reg_model[rd] = item_pc + 32'h4;
  endtask

  task append_jalr(string name,
                   int unsigned rd,
                   int unsigned rs1,
                   int imm_value);
    cpu_seq_item item;
    logic [31:0] item_pc;
    logic [11:0] imm_bits;

    item_pc  = instr_count * 4;
    imm_bits = imm_value[11:0];

    item = new_instr(name);
    item.instr_type = cpu_seq_item::JALR;
    item.opcode     = 7'b1100111;
    item.funct7     = 7'b0000000;
    item.funct3     = 3'b000;
    item.rs1        = rs1[4:0];
    item.rs2        = 5'd0;
    item.rd         = rd[4:0];
    item.imm        = imm_bits;
    item.imm_u      = '0;
    item.rs1_val    = reg_model[rs1];
    item.rs2_val    = 32'h0;

    prog_item.add_instr(item);

    if (rd != 0)
      reg_model[rd] = item_pc + 32'h4;
  endtask
endclass

class smoke_seq extends cpu_program_seq_base;
  `uvm_object_utils(smoke_seq)

  function new(string name = "smoke_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();
    seed_reg(1, 32'd10);
    seed_reg(2, 32'd5);
    append_rtype("smoke_add", 7'b0000000, 3'b000, 1, 2, 3);
    end_program();
  endtask
endclass

class long_dependency_stress_seq extends cpu_program_seq_base;
  `uvm_object_utils(long_dependency_stress_seq)

  function new(string name = "long_dependency_stress_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    seed_reg(1,  32'd17);
    seed_reg(2,  32'hFFFF_FFF7); // -9
    seed_reg(3,  32'd3);
    seed_reg(4,  32'd31);
    seed_reg(5,  32'd1);

    append_rtype("add_seed",      7'b0000000, 3'b000, 1, 2,  6);
    append_rtype("sub_chain",     7'b0100000, 3'b000, 6, 3,  7);
    append_rtype("add_rd_rs1",    7'b0000000, 3'b000, 7, 1,  7);
    append_rtype("xor_mix",       7'b0000000, 3'b100, 7, 2,  8);
    append_rtype("and_rd_rs1",    7'b0000000, 3'b111, 8, 1,  8);
    append_rtype("or_chain",      7'b0000000, 3'b110, 8, 3,  9);
    append_rtype("sll_31",        7'b0000000, 3'b001, 1, 4, 10);
    append_rtype("srl_31",        7'b0000000, 3'b101, 10, 4, 11);
    append_rtype("sra_neg",       7'b0100000, 3'b101, 2, 5, 12);
    append_rtype("slt_signed",    7'b0000000, 3'b010, 2, 1, 13);
    append_rtype("sltu_unsigned", 7'b0000000, 3'b011, 2, 1, 14);
    append_itype_alu("addi_neg1", 3'b000, 15, 13, -1);
    append_itype_alu("xori_ff",   3'b100, 16, 15, 255);
    append_itype_alu("andi_0f",   3'b111, 17, 16, 15);
    append_itype_alu("ori_40",    3'b110, 18, 17, 64);
    append_shift_imm("slli_31",   3'b001, 7'b0000000, 19, 18, 31);
    append_shift_imm("srli_31",   3'b101, 7'b0000000, 20, 19, 31);
    append_shift_imm("srai_2",    3'b101, 7'b0100000, 21, 12, 2);
    append_rtype("write_x0",      7'b0000000, 3'b000, 21, 1,  0);
    append_rtype("use_x0",        7'b0000000, 3'b000, 0, 21, 22);
    append_rtype("dep_final",     7'b0000000, 3'b000, 22, 7, 23);
    append_rtype("self_cancel",   7'b0100000, 3'b000, 23, 23, 24);
    append_rtype("xor_tail",      7'b0000000, 3'b100, 24, 18, 25);

    end_program();
  endtask
endclass

class memory_lane_stress_seq extends cpu_program_seq_base;
  `uvm_object_utils(memory_lane_stress_seq)

  function new(string name = "memory_lane_stress_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    seed_reg(10, 32'd256);
    seed_reg(11, 32'hFFFF_FF80); // -128
    seed_reg(12, 32'hFFFF_FFFE); // -2
    seed_reg(13, 32'd291);
    seed_reg(14, 32'd42);

    append_store("store_b0",   3'b000, 10, 11, 0);
    append_load("load_lb0",    3'b000, 16, 10, 0);
    append_load("load_lbu0",   3'b100, 17, 10, 0);
    append_store("store_h2",   3'b001, 10, 12, 2);
    append_load("load_lh2",    3'b001, 18, 10, 2);
    append_load("load_lhu2",   3'b101, 19, 10, 2);
    append_store("store_w4",   3'b010, 10, 13, 4);
    append_load("load_lw4",    3'b010, 20, 10, 4);
    append_store("store_b1",   3'b000, 10, 14, 1);
    append_load("load_lhu0",   3'b101, 21, 10, 0);
    append_load("load_lh0",    3'b001, 22, 10, 0);
    append_load("load_lbu1",   3'b100, 23, 10, 1);
    append_load("load_lb1",    3'b000, 24, 10, 1);
    append_rtype("sum_loaded", 7'b0000000, 3'b000, 20, 23, 25);
    append_rtype("diff_tail",  7'b0100000, 3'b000, 25, 14, 26);

    end_program();
  endtask
endclass

class alu_corner_stress_seq extends cpu_program_seq_base;
  `uvm_object_utils(alu_corner_stress_seq)

  function new(string name = "alu_corner_stress_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    seed_reg(1, 32'h0000_07FF); // +2047
    seed_reg(2, 32'hFFFF_F800); // -2048
    seed_reg(3, 32'hFFFF_FFFF); // -1
    seed_reg(4, 32'h0000_0001);
    seed_reg(5, 32'h0000_001F); // shift amount 31

    append_rtype("sum_to_minus1", 7'b0000000, 3'b000, 1, 2, 11);
    append_itype_alu("addi_self", 3'b000, 11, 11, 1);
    append_rtype("sub_from_zero", 7'b0100000, 3'b000, 0, 4, 12);
    append_rtype("slt_signed",    7'b0000000, 3'b010, 2, 1, 13);
    append_rtype("sltu_unsigned", 7'b0000000, 3'b011, 2, 1, 14);
    append_rtype("xor_full_mask", 7'b0000000, 3'b100, 11, 3, 15);
    append_rtype("and_keep_low",  7'b0000000, 3'b111, 3, 1, 16);
    append_rtype("or_negative",   7'b0000000, 3'b110, 0, 2, 17);
    append_rtype("sll_to_msb",    7'b0000000, 3'b001, 4, 5, 18);
    append_rtype("srl_back",      7'b0000000, 3'b101, 18, 5, 19);
    append_rtype("sra_signfill",  7'b0100000, 3'b101, 18, 5, 20);
    append_shift_imm("slli_31",   3'b001, 7'b0000000, 21, 4, 31);
    append_shift_imm("srli_31",   3'b101, 7'b0000000, 22, 21, 31);
    append_shift_imm("srai_31",   3'b101, 7'b0100000, 23, 21, 31);
    append_itype_alu("addi_edge_pos", 3'b000, 24, 2, 2047);
    append_itype_alu("addi_edge_neg", 3'b000, 25, 1, -2048);
    append_itype_alu("andi_neg",      3'b111, 26, 3, -2048);
    append_itype_alu("ori_max12",     3'b110, 27, 0, 2047);
    append_itype_alu("xori_neg1",     3'b100, 28, 3, -1);
    append_itype_alu("slti_signed",   3'b010, 29, 2, -2047);
    append_itype_alu("sltiu_large",   3'b011, 30, 1, -1);
    append_rtype("write_x0",          7'b0000000, 3'b000, 24, 25, 0);
    append_rtype("use_x0",            7'b0000000, 3'b000, 0, 30, 31);

    end_program();
  endtask
endclass

class long_mixed_queue_stress_seq extends cpu_program_seq_base;
  `uvm_object_utils(long_mixed_queue_stress_seq)

  function new(string name = "long_mixed_queue_stress_seq");
    super.new(name);
  endfunction

  task body();
    int round;
    int offset;
    int delta;
    int shamt;

    begin_program();

    seed_reg(1, 32'd37);
    seed_reg(2, 32'hFFFF_FFE0); // -32
    seed_reg(3, 32'd7);
    seed_reg(4, 32'd255);
    seed_reg(5, 32'd31);
    seed_reg(6, 32'd512);
    seed_reg(7, 32'hFFFF_FFFF); // -1
    seed_reg(8, 32'd3);
    seed_reg(9, 32'd11);

    for (round = 0; round < 16; round++) begin
      offset = (round % 8) * 4;
      delta  = ((round * 17) % 64) - 32;
      shamt  = (round * 7) % 32;

      append_itype_alu($sformatf("q_addi_acc_r%0d", round), 3'b000, 9, 9, delta);
      append_rtype($sformatf("q_xor_r%0d", round), 7'b0000000, 3'b100, 9, 1, 10);

      if ((round % 2) == 0)
        append_rtype($sformatf("q_add_dep_r%0d", round), 7'b0000000, 3'b000, 10, 2, 10);
      else
        append_rtype($sformatf("q_sub_dep_r%0d", round), 7'b0100000, 3'b000, 10, 2, 10);

      case (round % 3)
        0: append_shift_imm($sformatf("q_srai_r%0d", round), 3'b101, 7'b0100000, 11, 10, shamt);
        1: append_shift_imm($sformatf("q_srli_r%0d", round), 3'b101, 7'b0000000, 11, 10, shamt);
        default:
          append_shift_imm($sformatf("q_slli_r%0d", round), 3'b001, 7'b0000000, 11, 10, shamt);
      endcase

      append_rtype($sformatf("q_or_mask_r%0d", round), 7'b0000000, 3'b110, 11, 4, 12);
      append_store($sformatf("q_sw_r%0d", round), 3'b010, 6, 12, offset);
      append_load($sformatf("q_lw_r%0d", round), 3'b010, 13, 6, offset);
      append_store($sformatf("q_sb_r%0d", round), 3'b000, 6, 13, offset + (round % 4));
      append_load($sformatf("q_lbu_r%0d", round), 3'b100, 14, 6, offset + (round % 4));
      append_rtype($sformatf("q_add_feedback_r%0d", round), 7'b0000000, 3'b000, 14, 9, 9);

      if ((round % 2) == 0) begin
        append_store($sformatf("q_sh_r%0d", round), 3'b001, 6, 10, offset + 2);
        append_load($sformatf("q_lhu_r%0d", round), 3'b101, 15, 6, offset + 2);
        append_rtype($sformatf("q_xor_feedback_r%0d", round), 7'b0000000, 3'b100, 15, 9, 9);
      end
      else begin
        append_rtype($sformatf("q_write_x0_r%0d", round), 7'b0000000, 3'b000, 9, 8, 0);
        append_rtype($sformatf("q_use_x0_r%0d", round), 7'b0000000, 3'b000, 0, 9, 15);
        append_rtype($sformatf("q_and_feedback_r%0d", round), 7'b0000000, 3'b111, 15, 4, 9);
      end
    end

    end_program();
  endtask
endclass

class branch_control_stress_seq extends cpu_program_seq_base;
  `uvm_object_utils(branch_control_stress_seq)

  function new(string name = "branch_control_stress_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    seed_reg(1,  32'd5);
    seed_reg(2,  32'd5);
    seed_reg(3,  32'd7);
    seed_reg(4,  32'hFFFF_FFFF); // -1
    seed_reg(5,  32'd1);
    seed_reg(10, 32'd0);
    seed_reg(30, 32'd3);

    append_branch("beq_taken",        3'b000, 1, 2,  8);
    append_itype_alu("beq_skip",      3'b000, 20, 0, 11);
    append_itype_alu("beq_hit",       3'b000, 10, 10, 1);

    append_branch("beq_not_taken",    3'b000, 1, 3,  8);
    append_itype_alu("beq_fall",      3'b000, 10, 10, 2);
    append_itype_alu("beq_tail",      3'b000, 10, 10, 3);

    append_branch("bne_taken",        3'b001, 1, 3,  8);
    append_itype_alu("bne_skip",      3'b000, 21, 0, 22);
    append_itype_alu("bne_hit",       3'b000, 10, 10, 4);

    append_branch("bne_not_taken",    3'b001, 1, 2,  8);
    append_itype_alu("bne_fall",      3'b000, 10, 10, 5);
    append_itype_alu("bne_tail",      3'b000, 10, 10, 6);

    append_branch("blt_taken",        3'b100, 4, 5,  8);
    append_itype_alu("blt_skip",      3'b000, 22, 0, 33);
    append_itype_alu("blt_hit",       3'b000, 10, 10, 7);

    append_branch("blt_not_taken",    3'b100, 3, 1,  8);
    append_itype_alu("blt_fall",      3'b000, 10, 10, 8);
    append_itype_alu("blt_tail",      3'b000, 10, 10, 9);

    append_branch("bge_taken",        3'b101, 3, 1, 12);
    append_itype_alu("bge_skip0",     3'b000, 23, 0, 44);
    append_itype_alu("bge_skip1",     3'b000, 24, 0, 55);
    append_itype_alu("bge_hit",       3'b000, 10, 10, 10);

    append_branch("bge_not_taken",    3'b101, 4, 5,  8);
    append_itype_alu("bge_fall",      3'b000, 10, 10, 11);
    append_itype_alu("bge_tail",      3'b000, 10, 10, 12);

    append_branch("bltu_taken",       3'b110, 5, 4,  8);
    append_itype_alu("bltu_skip",     3'b000, 25, 0, 66);
    append_itype_alu("bltu_hit",      3'b000, 10, 10, 13);

    append_branch("bltu_not_taken",   3'b110, 4, 5,  8);
    append_itype_alu("bltu_fall",     3'b000, 10, 10, 14);
    append_itype_alu("bltu_tail",     3'b000, 10, 10, 15);

    append_branch("bgeu_taken",       3'b111, 4, 5,  8);
    append_itype_alu("bgeu_skip",     3'b000, 26, 0, 77);
    append_itype_alu("bgeu_hit",      3'b000, 10, 10, 16);

    append_branch("bgeu_not_taken",   3'b111, 5, 4,  8);
    append_itype_alu("bgeu_fall",     3'b000, 10, 10, 17);
    append_itype_alu("bgeu_tail",     3'b000, 10, 10, 18);

    append_itype_alu("loop_acc",      3'b000, 10, 10, 1);
    append_itype_alu("loop_dec",      3'b000, 30, 30, -1);
    append_branch("loop_back",        3'b001, 30, 0, -8);

    append_rtype("branch_tail",       7'b0000000, 3'b000, 10, 5, 11);

    end_program();
  endtask
endclass

class u_jump_coverage_seq extends cpu_program_seq_base;
  `uvm_object_utils(u_jump_coverage_seq)

  function new(string name = "u_jump_coverage_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    append_auipc("auipc_zero",   1, 20'h00000);
    append_lui("lui_zero",       2, 20'h00000);
    append_lui("lui_pos",        3, 20'h00001);
    append_lui("lui_neg",        4, 20'hFFFFF);
    append_lui("lui_minneg",     5, 20'h80000);
    append_auipc("auipc_pos",    6, 20'h00000);
    append_auipc("auipc_neg",    7, 20'hFFFFF);
    append_jal("jal_long",       8, 20);

    append_itype_alu("jal_skip0", 3'b000, 21, 0, 11);
    append_itype_alu("jal_skip1", 3'b000, 22, 0, 12);
    append_itype_alu("jal_skip2", 3'b000, 23, 0, 13);
    append_itype_alu("jal_skip3", 3'b000, 24, 0, 14);

    append_itype_alu("jalr_base", 3'b000, 9, 0, 64);
    append_jalr("jalr_jump",      10, 9, 12);

    append_itype_alu("jalr_skip0", 3'b000, 25, 0, 15);
    append_itype_alu("jalr_skip1", 3'b000, 26, 0, 16);
    append_itype_alu("jalr_skip2", 3'b000, 27, 0, 17);
    append_itype_alu("jalr_skip3", 3'b000, 28, 0, 18);
    append_itype_alu("jalr_skip4", 3'b000, 29, 0, 19);

    append_rtype("tail_add_links", 7'b0000000, 3'b000, 8, 10, 30);
    append_rtype("tail_or_lui",    7'b0000000, 3'b110, 30, 3, 31);

    end_program();
  endtask
endclass

class auipc_minneg_coverage_seq extends cpu_program_seq_base;
  `uvm_object_utils(auipc_minneg_coverage_seq)

  function new(string name = "auipc_minneg_coverage_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    append_auipc("auipc_minneg", 1, 20'h80000);
    append_itype_alu("tail_addi", 3'b000, 2, 0, 7);
    append_rtype("tail_xor",      7'b0000000, 3'b100, 2, 2, 3);

    end_program();
  endtask
endclass

class result_memory_extreme_seq extends cpu_program_seq_base;
  `uvm_object_utils(result_memory_extreme_seq)

  function new(string name = "result_memory_extreme_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    seed_reg(10, 32'd256);
    seed_reg(11, 32'd1);

    append_lui("mk_minneg",       1, 20'h80000);
    append_itype_alu("alu_i_max", 3'b000, 2, 1, -1);
    append_itype_alu("neg_one",   3'b000, 3, 0, -1);
    append_rtype("alu_r_max",     7'b0000000, 3'b000, 1, 3, 4);

    append_store("sw_zero",       3'b010, 10, 0, 0);
    append_load("lw_zero",        3'b010, 12, 10, 0);
    append_store("sh_low_one",    3'b001, 10, 11, 0);
    append_load("lhu_one",        3'b101, 13, 10, 0);
    append_store("sw_maxpos",     3'b010, 10, 2, 8);
    append_load("lw_maxpos",      3'b010, 14, 10, 8);
    append_store("sw_minneg",     3'b010, 10, 1, 12);
    append_load("lw_minneg",      3'b010, 15, 10, 12);
    append_rtype("tail_all_ones", 7'b0000000, 3'b100, 14, 15, 16);

    end_program();
  endtask
endclass

class compare_shift_gap_seq extends cpu_program_seq_base;
  `uvm_object_utils(compare_shift_gap_seq)

  function new(string name = "compare_shift_gap_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    seed_reg(2,  32'h0000_0001);
    seed_reg(3,  32'h0000_0000);
    seed_reg(4,  32'h0000_0005);
    seed_reg(5,  32'h0000_0007);
    seed_reg(6,  32'h0000_0003);
    seed_reg(7,  32'h0000_0002);
    seed_reg(8,  32'h0000_0000); // shamt 0
    seed_reg(9,  32'h0000_0001); // shamt 1
    seed_reg(10, 32'h0000_0005); // shamt middle
    seed_reg(11, 32'h0000_0010); // positive shift source

    append_lui("mk_minneg",       1, 20'h80000);
    append_rtype("sub_overflow",   7'b0100000, 3'b000, 1,  2, 12);

    append_rtype("sll_zero",       7'b0000000, 3'b001, 11, 8, 13);
    append_rtype("sll_one",        7'b0000000, 3'b001, 11, 9, 14);
    append_rtype("sll_middle",     7'b0000000, 3'b001, 11, 10, 15);
    append_shift_imm("slli_zero",  3'b001, 7'b0000000, 16, 11, 0);
    append_shift_imm("slli_one",   3'b001, 7'b0000000, 17, 11, 1);

    append_rtype("srl_zero",       7'b0000000, 3'b101, 3,  8, 18);
    append_rtype("srl_one",        7'b0000000, 3'b101, 11, 9, 19);
    append_rtype("srl_middle",     7'b0000000, 3'b101, 11, 10, 20);
    append_shift_imm("srli_zero",  3'b101, 7'b0000000, 21, 3,  0);
    append_shift_imm("srli_one",   3'b101, 7'b0000000, 22, 11, 1);

    append_rtype("sra_zero",       7'b0100000, 3'b101, 3,  8, 23);
    append_rtype("sra_middle",     7'b0100000, 3'b101, 11, 10, 24);
    append_shift_imm("srai_zero",  3'b101, 7'b0100000, 25, 3,  0);
    append_shift_imm("srai_one",   3'b101, 7'b0100000, 26, 11, 1);

    append_rtype("slt_eq",         7'b0000000, 3'b010, 4,  4, 27);
    append_rtype("slt_gt",         7'b0000000, 3'b010, 5,  6, 28);
    append_itype_alu("slti_eq",    3'b010, 29, 4,  5);
    append_itype_alu("slti_gt",    3'b010, 30, 5,  3);
    append_rtype("sltu_lt",        7'b0000000, 3'b011, 2,  7, 31);
    append_rtype("sltu_eq",        7'b0000000, 3'b011, 4,  4, 12);
    append_itype_alu("sltiu_eq",   3'b011, 13, 4,  5);
    append_itype_alu("sltiu_gt",   3'b011, 14, 5,  3);

    append_rtype("add_rs2_x0",     7'b0000000, 3'b000, 4,  0, 15);

    append_branch("blt_eq",        3'b100, 4, 4, 8);
    append_itype_alu("blt_eq_fall",3'b000, 16, 0, 1);
    append_itype_alu("blt_eq_tail",3'b000, 16, 16, 1);

    append_branch("bge_eq",        3'b101, 4, 4, 8);
    append_itype_alu("bge_eq_skip",3'b000, 17, 0, 99);
    append_itype_alu("bge_eq_hit", 3'b000, 17, 0, 2);

    append_branch("bltu_eq",       3'b110, 4, 4, 8);
    append_itype_alu("bltu_eq_fall", 3'b000, 18, 0, 3);
    append_itype_alu("bltu_eq_tail", 3'b000, 18, 18, 1);

    append_branch("bgeu_eq",       3'b111, 4, 4, 8);
    append_itype_alu("bgeu_eq_skip", 3'b000, 19, 0, 88);
    append_itype_alu("bgeu_eq_hit",  3'b000, 19, 0, 4);

    end_program();
  endtask
endclass

class memory_x0_gap_seq extends cpu_program_seq_base;
  `uvm_object_utils(memory_x0_gap_seq)

  function new(string name = "memory_x0_gap_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    seed_reg(1, 32'h0000_0001);
    seed_reg(2, 32'hFFFF_FFFF);

    append_lui("mk_maxpos_hi",    3, 20'h80000);
    append_itype_alu("mk_maxpos", 3'b000, 3, 3, -1);
    append_lui("mk_minneg",       4, 20'h80000);

    append_lui("lui_rd_x0",        0, 20'h12345);
    append_auipc("auipc_rd_x0",    0, 20'h00001);
    append_itype_alu("addi_rd_x0", 3'b000, 0, 1, 5);

    append_store("sb_zero",        3'b000, 0, 0,  0);
    append_load("lb_zero",         3'b000, 10, 0, 0);
    append_load("lbu_zero",        3'b100, 11, 0, 0);

    append_store("sh_zero",        3'b001, 0, 0,  4);
    append_load("lh_zero",         3'b001, 12, 0, 4);
    append_load("lhu_zero",        3'b101, 13, 0, 4);

    append_store("sb_one",         3'b000, 0, 1,  8);
    append_store("sw_one",         3'b010, 0, 1, 12);
    append_load("lw_rd_x0",        3'b010, 0,  0, 12);

    append_store("sh_allones",     3'b001, 0, 2, 16);
    append_store("sb_maxpos",      3'b000, 0, 3, 20);
    append_store("sh_maxpos",      3'b001, 0, 3, 24);
    append_store("sb_minneg",      3'b000, 0, 4, 28);
    append_store("sh_minneg",      3'b001, 0, 4, 32);

    append_branch("bne_rs1_x0",    3'b001, 0, 1, 8);
    append_itype_alu("bne_x0_skip",3'b000, 14, 0, 55);
    append_itype_alu("bne_x0_hit", 3'b000, 14, 0, 6);

    end_program();
  endtask
endclass

class jump_link_gap_seq extends cpu_program_seq_base;
  `uvm_object_utils(jump_link_gap_seq)

  function new(string name = "jump_link_gap_seq");
    super.new(name);
  endfunction

  task body();
    begin_program();

    append_jal("jal_link_x1",      1, 8);
    append_itype_alu("jal_skip",   3'b000, 20, 0, 11);
    append_itype_alu("jal_hit",    3'b000, 21, 0, 1);

    append_jal("jal_link_x0",      0, 8);
    append_itype_alu("jal_x0_skip",3'b000, 22, 0, 12);
    append_itype_alu("jal_x0_hit", 3'b000, 23, 0, 2);

    append_jalr("jalr_x0_jump",    0, 0, 40);
    append_itype_alu("jalr_skip0", 3'b000, 24, 0, 13);
    append_itype_alu("jalr_skip1", 3'b000, 25, 0, 14);
    append_itype_alu("jalr_skip2", 3'b000, 26, 0, 15);

    append_rtype("link_tail_add",  7'b0000000, 3'b000, 1, 21, 27);
    append_rtype("link_tail_or",   7'b0000000, 3'b110, 27, 23, 28);

    end_program();
  endtask
endclass
