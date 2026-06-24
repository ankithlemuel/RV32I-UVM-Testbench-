// tb_top.sv
`timescale 1ns/1ps
module tb_top;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import riscv_tb_pkg::*;
  // include your test file here once written

  // ── Clock ────────────────────────────────────────────────
  logic clk;
  initial clk = 0;
  always #5 clk = ~clk;  // 100MHz

  // ── Interface ────────────────────────────────────────────
  cpu_if dut_if (.clk(clk));

  // ── DUT ──────────────────────────────────────────────────
  riscv_core_with_mem dut (
    .clk              (clk),
    .reset            (dut_if.reset),
    .write_inst       (dut_if.write_inst),
    .inst_mem_write_en(dut_if.inst_mem_write_en)
  );

  // ── Hierarchical assigns: internal wires → interface ─────

  // Top-level wrapper wires (directly accessible)
  assign dut_if.pc_address  = dut.pc_address;
  assign dut_if.instr_pc    = dut.instr_pc;
  assign dut_if.next_pc     = dut.cpu.retire_next_pc;
  assign dut_if.instruction = dut.instruction;
  assign dut_if.alu_out     = dut.alu_out;
  assign dut_if.mem_write   = dut.mem_write;
  assign dut_if.mem_read    = dut.mem_read;
  assign dut_if.fn3         = dut.fn3;
  assign dut_if.opcode      = dut.opcode;
  assign dut_if.rs2_data    = dut.rs2_data;
  assign dut_if.byte_enable = dut.byte_enable;
  assign dut_if.flush_fetch = dut.flush_fetch;

  // Data memory signals (one level down)
  assign dut_if.dmem_addr   = dut.data_memory.addr;
  assign dut_if.dmem_wdata  = dut.data_memory.write_data;
  assign dut_if.dmem_rdata  = dut.data_memory.read_data;

  // Writeback signals (two levels down, through cpu)
  // wb_data is a wire in single_cycle_riscV
  assign dut_if.wb_data     = dut.cpu.wb_data;

  // reg_write and rd are wires inside id_stage
  // Note: reg_write is declared as (* KEEP="TRUE" *) wire in id_stage
  assign dut_if.reg_write   = dut.cpu.id_st.reg_write;
  assign dut_if.rd_sel      = dut.cpu.id_st.rd;
  assign dut_if.aluop       = dut.cpu.id_st.aluop;
  assign dut_if.memtoreg    = dut.cpu.id_st.memtoreg;
  assign dut_if.alu_src     = dut.cpu.id_st.alu_src;
  assign dut_if.branch      = dut.cpu.id_st.branch;
  assign dut_if.mux_inp     = dut.cpu.id_st.mux_inp;
  assign dut_if.alu_ctrl    = dut.cpu.ex_st.alu_operation;
  assign dut_if.wb_u_control = dut.cpu.wb_st.U_control;

  // ── UVM config db + test kickoff ─────────────────────────
  initial begin
    uvm_config_db #(virtual cpu_if)::set(
      null, "uvm_test_top", "vif", dut_if
    );
    // Safe initial state
    dut_if.reset             = 1;
    dut_if.write_inst        = 32'h0;
    dut_if.inst_mem_write_en = 0;

    run_test("riscv_base_test");
  end

  // ── Timeout watchdog ─────────────────────────────────────
  initial begin
    #500_000;
    $fatal(1, "TIMEOUT: simulation exceeded 500us");
  end

endmodule
