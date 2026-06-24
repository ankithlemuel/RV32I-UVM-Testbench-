// riscv_tb_pkg.sv
package riscv_tb_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  // ── Types first ─────────────────────────────────────────
  `include "retire_txn.sv"
  `include "transaction.sv"
  `include "program_item.sv"

  // ── Config ──────────────────────────────────────────────
  `include "riscv_config.sv"

  // ── Agent components ────────────────────────────────────
  `include "driver.sv"
  `include "monitor.sv"
  `include "sequencer.sv"
  `include "agent_top.sv"

  // ── Scoreboard ──────────────────────────────────────────
  `include "cpu_scoreboard.sv"

  // ── Environment ─────────────────────────────────────────
  `include "cpu_env.sv"

  // ── Sequences ───────────────────────────────────────────
  `include "seqs.sv"

  // ── Tests ───────────────────────────────────────────────
  `include "riscv_test.sv"

endpackage
