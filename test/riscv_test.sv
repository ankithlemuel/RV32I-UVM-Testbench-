class riscv_base_test extends uvm_test;
  `uvm_component_utils(riscv_base_test)

  cpu_env      env;
  riscv_config cfgh;

  function new(string name = "riscv_base_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    cfgh = riscv_config::type_id::create("cfgh");
    env  = cpu_env::type_id::create("env", this);

    if (!uvm_config_db #(virtual cpu_if)::get(this, "", "vif", cfgh.vif))
      `uvm_fatal("TEST", "No virtual interface found in config db")

    uvm_config_db #(riscv_config)::set(this, "env", "cfg", cfgh);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return smoke_seq::get_type();
  endfunction

  task run_phase(uvm_phase phase);
    uvm_object        seq_obj;
    uvm_sequence_base seq;

    phase.raise_objection(this);

    seq_obj = get_sequence_type().create_object("seq");
    if (!$cast(seq, seq_obj))
      `uvm_fatal("TEST", "Failed to create sequence object")

    seq.start(env.agnth.seqrh);
    #100;

    phase.drop_objection(this);
  endtask
endclass

class riscv_long_dependency_test extends riscv_base_test;
  `uvm_component_utils(riscv_long_dependency_test)

  function new(string name = "riscv_long_dependency_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return long_dependency_stress_seq::get_type();
  endfunction
endclass

class riscv_memory_lane_test extends riscv_base_test;
  `uvm_component_utils(riscv_memory_lane_test)

  function new(string name = "riscv_memory_lane_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return memory_lane_stress_seq::get_type();
  endfunction
endclass

class riscv_alu_corner_test extends riscv_base_test;
  `uvm_component_utils(riscv_alu_corner_test)

  function new(string name = "riscv_alu_corner_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return alu_corner_stress_seq::get_type();
  endfunction
endclass

class riscv_long_mixed_queue_test extends riscv_base_test;
  `uvm_component_utils(riscv_long_mixed_queue_test)

  function new(string name = "riscv_long_mixed_queue_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return long_mixed_queue_stress_seq::get_type();
  endfunction
endclass

class riscv_branch_control_test extends riscv_base_test;
  `uvm_component_utils(riscv_branch_control_test)

  function new(string name = "riscv_branch_control_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return branch_control_stress_seq::get_type();
  endfunction
endclass

class riscv_u_jump_coverage_test extends riscv_base_test;
  `uvm_component_utils(riscv_u_jump_coverage_test)

  function new(string name = "riscv_u_jump_coverage_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return u_jump_coverage_seq::get_type();
  endfunction
endclass

class riscv_auipc_minneg_test extends riscv_base_test;
  `uvm_component_utils(riscv_auipc_minneg_test)

  function new(string name = "riscv_auipc_minneg_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return auipc_minneg_coverage_seq::get_type();
  endfunction
endclass

class riscv_result_memory_extreme_test extends riscv_base_test;
  `uvm_component_utils(riscv_result_memory_extreme_test)

  function new(string name = "riscv_result_memory_extreme_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return result_memory_extreme_seq::get_type();
  endfunction
endclass

class riscv_compare_shift_gap_test extends riscv_base_test;
  `uvm_component_utils(riscv_compare_shift_gap_test)

  function new(string name = "riscv_compare_shift_gap_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return compare_shift_gap_seq::get_type();
  endfunction
endclass

class riscv_memory_x0_gap_test extends riscv_base_test;
  `uvm_component_utils(riscv_memory_x0_gap_test)

  function new(string name = "riscv_memory_x0_gap_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return memory_x0_gap_seq::get_type();
  endfunction
endclass

class riscv_jump_link_gap_test extends riscv_base_test;
  `uvm_component_utils(riscv_jump_link_gap_test)

  function new(string name = "riscv_jump_link_gap_test",
               uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function uvm_object_wrapper get_sequence_type();
    return jump_link_gap_seq::get_type();
  endfunction
endclass
