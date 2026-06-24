class agent_top extends uvm_agent;

    `uvm_component_utils(agent_top)
    cpu_driver drvh;
    cpu_monitor monh;
    sequencer seqrh;

    riscv_config cfgh;


    function new(string name = "agent_top",uvm_component parent);
        super.new(name,parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if(!uvm_config_db #(riscv_config)::get(this,"","cfg",cfgh))
            `uvm_fatal("CONFIG","Cannot get() in agent")
        seqrh = sequencer::type_id::create("seqrh",this);
        monh = cpu_monitor::type_id::create("monh",this);
        drvh = cpu_driver::type_id::create("drvh",this);

        uvm_config_db #(riscv_config)::set(this,"drvh","cfg",cfgh);
        uvm_config_db #(riscv_config)::set(this,"monh","cfg",cfgh);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        drvh.seq_item_port.connect(seqrh.seq_item_export);
    endfunction
endclass