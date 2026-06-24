class cpu_program_item extends uvm_sequence_item;
  `uvm_object_utils(cpu_program_item)

  cpu_seq_item instr_q[$];
  bit          auto_setup = 1'b1;

  function new(string name = "cpu_program_item");
    super.new(name);
  endfunction

  function void add_instr(cpu_seq_item item);
    instr_q.push_back(item.duplicate());
  endfunction

  function int unsigned size();
    return instr_q.size();
  endfunction

  function string convert2string();
    return $sformatf("auto_setup=%0b instr_count=%0d",
                     auto_setup, instr_q.size());
  endfunction
endclass
