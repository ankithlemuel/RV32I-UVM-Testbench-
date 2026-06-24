// cpu_if.sv
`timescale 1ns/1ps
interface cpu_if (input logic clk);

  // ── Signals you drive (DUT ports) ───────────────────────
  logic        reset;
  logic [31:0] write_inst;
  logic        inst_mem_write_en;

  // ── Internal DUT signals (assigned in tb_top) ───────────
  logic [31:0] pc_address;       // dut.pc_address
  logic [31:0] instr_pc;         // dut.instr_pc
  logic [31:0] next_pc;          // dut.cpu.if_st.pc_next
  logic [31:0] instruction;      // dut.instruction
  logic [31:0] alu_out;          // dut.alu_out
  logic [31:0] wb_data;          // dut.cpu.wb_data  ← writeback value
  logic        reg_write;        // dut.cpu.id_st.reg_write (buried in id_stage)
  logic [4:0]  rd_sel;           // dut.cpu.id_st.rd
  logic        mem_write;        // dut.mem_write
  logic        mem_read;         // dut.mem_read
  logic [2:0]  fn3;              // dut.fn3
  logic [6:0]  opcode;           // dut.opcode
  logic [31:0] rs2_data;         // dut.rs2_data (store data)
  logic [31:0] dmem_addr;        // dut.data_memory.addr
  logic [31:0] dmem_wdata;       // dut.data_memory.write_data
  logic [31:0] dmem_rdata;       // dut.data_memory.read_data
  logic [3:0]  byte_enable;      // dut.byte_enable
  logic [2:0]  aluop;            // dut.cpu.id_st.aluop
  logic [1:0]  memtoreg;         // dut.cpu.id_st.memtoreg
  logic        alu_src;          // dut.cpu.id_st.alu_src
  logic        branch;           // dut.cpu.id_st.branch
  logic        mux_inp;          // dut.cpu.id_st.mux_inp
  logic [3:0]  alu_ctrl;         // dut.cpu.ex_st.alu_operation
  logic [1:0]  wb_u_control;     // dut.cpu.wb_st.U_control
  logic        flush_fetch;      // dut.flush_fetch

  // ── Clocking block: driver ───────────────────────────────
  clocking driver_cb @(posedge clk);
    default input #1step output #1;
    output reset;
    output write_inst;
    output inst_mem_write_en;
  endclocking

  // ── Clocking block: monitor ──────────────────────────────
  // Samples late in the cycle before the state update at this rising edge.
  clocking monitor_cb @(posedge clk);
    default input #1step;
    input pc_address;
    input instr_pc;
    input next_pc;
    input instruction;
    input alu_out;
    input wb_data;
    input reg_write;
    input rd_sel;
    input mem_write;
    input mem_read;
    input fn3;
    input opcode;
    input rs2_data;
    input dmem_addr;
    input dmem_wdata;
    input dmem_rdata;
    input byte_enable;
    input aluop;
    input memtoreg;
    input alu_src;
    input branch;
    input mux_inp;
    input alu_ctrl;
    input wb_u_control;
    input flush_fetch;
  endclocking

  modport driver_mp  (clocking driver_cb,  input clk);
  modport monitor_mp (clocking monitor_cb, input clk);

endinterface
