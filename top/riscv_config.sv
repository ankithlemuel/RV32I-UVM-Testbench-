
// riscv_config.sv
class riscv_config extends uvm_object;
  `uvm_object_utils(riscv_config)

  virtual cpu_if vif;

  // How many instructions per test sequence
  int unsigned num_instructions = 20;

  // Base address where instructions are loaded in IMEM
  logic [31:0] load_base_addr = 32'h0000_0000;

  function new(string name = "riscv_config");
    super.new(name);
  endfunction

endclass
