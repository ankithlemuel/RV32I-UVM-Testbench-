// cpu_driver.sv
class cpu_driver extends uvm_driver #(cpu_program_item);
  `uvm_component_utils(cpu_driver)
  uvm_analysis_port #(cpu_seq_item) item_ap;

  riscv_config cfg;

  function new(string name = "cpu_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db #(riscv_config)::get(this, "", "cfg", cfg))
      `uvm_fatal("DRV", "No config object found in config db")
    item_ap = new("item_ap", this);
  endfunction

  task run_phase(uvm_phase phase);
    cpu_program_item prog_item;

    cfg.vif.driver_cb.reset             <= 1;
    cfg.vif.driver_cb.inst_mem_write_en <= 0;
    cfg.vif.driver_cb.write_inst        <= 32'h0;
    @(cfg.vif.driver_cb);

    forever begin
      seq_item_port.get_next_item(prog_item);
      drive_program(prog_item);
      seq_item_port.item_done();
    end
  endtask

  task drive_program(cpu_program_item prog_item);
    cpu_seq_item    program_items[$];
    logic [31:0]    program_words[$];
    logic [31:0]    current_pc;
    logic [31:0]    next_pc;
    logic [31:0]    halt_pc;
    int unsigned    current_idx;
    int unsigned    retire_count;
    int unsigned    max_retire_count;

    build_program_image(prog_item, program_items, program_words);

    cfg.vif.driver_cb.reset             <= 1;
    cfg.vif.driver_cb.inst_mem_write_en <= 0;
    cfg.vif.driver_cb.write_inst        <= 32'h0;
    @(cfg.vif.driver_cb);

    foreach (program_words[idx])
      deposit_imem_word(idx * 4, program_words[idx]);
    deposit_imem_word(program_words.size() * 4, 32'h0000_006F);

    cfg.vif.driver_cb.reset <= 0;
    repeat(2) @(cfg.vif.driver_cb);

    current_pc        = 32'h0;
    halt_pc           = program_words.size() * 4;
    max_retire_count  = (program_items.size() == 0) ? 1 : (program_items.size() * 8);

    for (retire_count = 0; retire_count < max_retire_count; retire_count++) begin
      if (current_pc == halt_pc)
        break;

      if (current_pc[1:0] != 2'b00) begin
        `uvm_fatal("DRV", $sformatf(
          "Program counter advanced to unaligned address 0x%08h",
          current_pc))
      end

      current_idx = current_pc[31:2];
      if (current_idx >= program_items.size()) begin
        `uvm_fatal("DRV", $sformatf(
          "Program counter advanced outside tracked image: pc=0x%08h size=%0d",
          current_pc, program_items.size()))
      end

      item_ap.write(program_items[current_idx].duplicate());
      wait_for_retire(program_items[current_idx].to_instr(), next_pc);
      current_pc = next_pc;
    end

    if (current_pc != halt_pc) begin
      `uvm_fatal("DRV", $sformatf(
        "Program did not converge to halt slot. Final pc=0x%08h halt=0x%08h after %0d retires",
        current_pc, halt_pc, retire_count))
    end

    @(cfg.vif.driver_cb);
  endtask

  task build_program_image(
    input cpu_program_item prog_item,
    ref cpu_seq_item       program_items[$],
    ref logic [31:0]       program_words[$]
  );
    bit          has_initial_value[32];
    bit          written_in_program[32];
    logic [31:0] initial_value[32];
    int unsigned setup_reg_order[$];
    cpu_seq_item setup_items[$];
    cpu_seq_item all_items[$];
    cpu_seq_item item_copy;

    if (prog_item.size() == 0)
      `uvm_fatal("DRV", "Program item contained zero real instructions")

    foreach (written_in_program[idx])
      written_in_program[idx] = 0;
    written_in_program[0] = 1;

    foreach (prog_item.instr_q[idx]) begin
      item_copy = prog_item.instr_q[idx].duplicate($sformatf("prog_item_%0d", idx));
      program_items.push_back(item_copy);
      validate_operand_setup(item_copy);

      if (prog_item.auto_setup) begin
        maybe_add_initial_setup(item_copy.rs1, item_copy.rs1_val,
                                opcode_uses_rs1(item_copy.opcode),
                                written_in_program, has_initial_value,
                                initial_value, setup_reg_order);
        maybe_add_initial_setup(item_copy.rs2, item_copy.rs2_val,
                                opcode_uses_rs2(item_copy.opcode),
                                written_in_program, has_initial_value,
                                initial_value, setup_reg_order);
      end

      if (opcode_writes_rd(item_copy.opcode) && item_copy.rd != 5'd0)
        written_in_program[item_copy.rd] = 1;
    end

    if (prog_item.auto_setup) begin
      foreach (setup_reg_order[idx])
        setup_items.push_back(build_addi_setup_item(
          setup_reg_order[idx][4:0],
          initial_value[setup_reg_order[idx]]
        ));
    end

    foreach (setup_items[idx])
      program_words.push_back(setup_items[idx].to_instr());
    foreach (program_items[idx])
      program_words.push_back(program_items[idx].to_instr());

    if (setup_items.size() > 0) begin
      foreach (setup_items[idx])
        all_items.push_back(setup_items[idx]);
      foreach (program_items[idx])
        all_items.push_back(program_items[idx]);
      program_items = all_items;
    end
  endtask

  task maybe_add_initial_setup(
    input logic [4:0]  reg_idx,
    input logic [31:0] reg_value,
    input bit          operand_used,
    ref bit            written_in_program[32],
    ref bit            has_initial_value[32],
    ref logic [31:0]   initial_value[32],
    ref int unsigned   setup_reg_order[$]
  );
    if (!operand_used || reg_idx == 5'd0 || written_in_program[reg_idx])
      return;

    if (!fits_addi_imm(reg_value)) begin
      `uvm_fatal("DRV", $sformatf(
        "Auto-setup value 0x%08h for x%0d does not fit a single ADDI preload",
        reg_value, reg_idx))
    end

    if (!has_initial_value[reg_idx]) begin
      has_initial_value[reg_idx] = 1;
      initial_value[reg_idx]     = reg_value;
      setup_reg_order.push_back(reg_idx);
    end
    else if (initial_value[reg_idx] !== reg_value) begin
      `uvm_fatal("DRV", $sformatf(
        "Conflicting initial values requested for x%0d (%08h vs %08h)",
        reg_idx, initial_value[reg_idx], reg_value))
    end
  endtask

  function logic [31:0] build_addi(
    input logic [4:0]  rd,
    input logic [4:0]  rs1,
    input logic [11:0] imm
  );
    return {imm, rs1, 3'b000, rd, 7'b0010011};
  endfunction

  function cpu_seq_item build_addi_setup_item(
    input logic [4:0]  rd,
    input logic [31:0] value
  );
    cpu_seq_item setup_item;

    setup_item = cpu_seq_item::type_id::create($sformatf("setup_x%0d", rd));
    setup_item.instr_type = cpu_seq_item::ALU_I;
    setup_item.opcode     = 7'b0010011;
    setup_item.funct3     = 3'b000;
    setup_item.funct7     = 7'b0000000;
    setup_item.rs1        = 5'd0;
    setup_item.rs2        = 5'd0;
    setup_item.rd         = rd;
    setup_item.imm        = value[11:0];
    setup_item.imm_u      = '0;
    setup_item.rs1_val    = 32'h0;
    setup_item.rs2_val    = 32'h0;
    return setup_item;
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

  function bit fits_addi_imm(input logic [31:0] value);
    return (value[31:11] == 21'h0) || (value[31:11] == 21'h1F_FFFF);
  endfunction

  function void validate_operand_setup(cpu_seq_item item);
    if (item.rs1 == 5'd0 && item.rs1_val !== 32'h0)
      `uvm_fatal("DRV", $sformatf(
        "Invalid stimulus: x0 cannot be preloaded, but rs1_val=%08h",
        item.rs1_val))

    if (item.rs2 == 5'd0 && item.rs2_val !== 32'h0)
      `uvm_fatal("DRV", $sformatf(
        "Invalid stimulus: x0 cannot be preloaded, but rs2_val=%08h",
        item.rs2_val))
  endfunction

  task wait_for_retire(input logic [31:0] instr_word,
                       output logic [31:0] next_pc);
    forever begin
      @(cfg.vif.monitor_cb);

      if (cfg.vif.reset)
        continue;

      if (cfg.vif.monitor_cb.instruction === 32'h0000_0013)
        continue;

      if (cfg.vif.monitor_cb.instruction === 32'h0000_006F &&
          cfg.vif.monitor_cb.rd_sel == 5'd0)
        continue;

      if (cfg.vif.monitor_cb.instruction === instr_word &&
          (cfg.vif.monitor_cb.reg_write ||
           cfg.vif.monitor_cb.mem_write ||
           cfg.vif.monitor_cb.mem_read ||
           (cfg.vif.monitor_cb.opcode inside {7'b1100011, 7'b1100111})))
      begin
        next_pc = cfg.vif.monitor_cb.next_pc;
        return;
      end
    end
  endtask

  task deposit_imem_word(input int addr, input logic [31:0] word);
    deposit_imem_byte(addr + 0, word[7:0]);
    deposit_imem_byte(addr + 1, word[15:8]);
    deposit_imem_byte(addr + 2, word[23:16]);
    deposit_imem_byte(addr + 3, word[31:24]);
  endtask

  task deposit_imem_byte(input int addr, input logic [7:0] val);
    string path;
    path = $sformatf("tb_top.dut.inst_mem.mem[%0d]", addr);
    if (!uvm_hdl_deposit(path, val))
      `uvm_error("DRV", $sformatf(
        "IMEM deposit failed at byte %0d", addr))
  endtask

endclass
