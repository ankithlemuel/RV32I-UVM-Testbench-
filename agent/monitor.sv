// cpu_monitor.sv
class cpu_monitor extends uvm_monitor;
  `uvm_component_utils(cpu_monitor)
  riscv_config cfg;
  uvm_analysis_port #(retire_txn) ap;

  function new(string name = "cpu_monitor", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db #(riscv_config)::get(this, "", "cfg", cfg))
      `uvm_fatal("MON", "No config object found in config db")
  endfunction

  task run_phase(uvm_phase phase);
    retire_txn txn;

    forever begin
      @(cfg.vif.monitor_cb);

      if (cfg.vif.reset) begin
        continue;
      end

      if (!should_track_cycle())
        continue;

      `uvm_info("MON_DBG", $sformatf(
        "RETIRE | instr=%08h opcode=%07b wb=%08h rd=x%0d",
        cfg.vif.monitor_cb.instruction,
        cfg.vif.monitor_cb.opcode,
        cfg.vif.monitor_cb.wb_data,
        cfg.vif.monitor_cb.rd_sel), UVM_NONE)

      txn = retire_txn::type_id::create("txn");

      txn.instr_word   = cfg.vif.monitor_cb.instruction;
      txn.opcode       = cfg.vif.monitor_cb.opcode;
      txn.funct3       = cfg.vif.monitor_cb.fn3;
      txn.rd           = cfg.vif.monitor_cb.rd_sel;
      txn.reg_write    = cfg.vif.monitor_cb.reg_write;

      txn.wb_data      = cfg.vif.monitor_cb.wb_data;

      txn.mem_read     = cfg.vif.monitor_cb.mem_read;
      txn.mem_write    = cfg.vif.monitor_cb.mem_write;
      txn.dmem_addr    = cfg.vif.monitor_cb.dmem_addr;
      txn.dmem_wdata   = cfg.vif.monitor_cb.dmem_wdata;
      txn.dmem_rdata   = cfg.vif.monitor_cb.dmem_rdata;
      txn.byte_enable  = cfg.vif.monitor_cb.byte_enable;
      txn.aluop        = cfg.vif.monitor_cb.aluop;
      txn.memtoreg     = cfg.vif.monitor_cb.memtoreg;
      txn.alu_src      = cfg.vif.monitor_cb.alu_src;
      txn.branch       = cfg.vif.monitor_cb.branch;
      txn.mux_inp      = cfg.vif.monitor_cb.mux_inp;
      txn.alu_ctrl     = cfg.vif.monitor_cb.alu_ctrl;
      txn.wb_u_control = cfg.vif.monitor_cb.wb_u_control;
      txn.flush_fetch  = cfg.vif.monitor_cb.flush_fetch;

      txn.pc_before    = cfg.vif.monitor_cb.instr_pc;
      txn.pc_after     = cfg.vif.monitor_cb.next_pc;

      `uvm_info("MON", txn.convert2string(), UVM_HIGH)
      ap.write(txn);
    end
  endtask

  function bit should_track_cycle();
    logic [31:0] instr_word;

    instr_word = cfg.vif.monitor_cb.instruction;

    // Ignore architectural NOPs injected during reset/fetch gaps.
    if (instr_word === 32'h0000_0013)
      return 0;

    // Ignore the fixed TB halt loop (JAL x0, 0).
    if (instr_word === 32'h0000_006F && cfg.vif.monitor_cb.rd_sel == 5'd0)
      return 0;

    if (cfg.vif.monitor_cb.reg_write ||
        cfg.vif.monitor_cb.mem_write ||
        cfg.vif.monitor_cb.mem_read)
      return 1;

    // Branches and JALR can retire without writeback.
    if (cfg.vif.monitor_cb.opcode inside {7'b1100011, 7'b1100111})
      return 1;

    return 0;
  endfunction

endclass
