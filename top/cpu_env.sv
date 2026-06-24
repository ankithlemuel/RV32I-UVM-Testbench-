class cpu_env extends uvm_env;

`uvm_component_utils(cpu_env)
agent_top agnth;
cpu_scoreboard sbrh;

riscv_config cfgh;

function new(string name = "cpu_env",uvm_component parent);
    super.new(name,parent);
endfunction

function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    if(!uvm_config_db #(riscv_config)::get(this,"","cfg",cfgh))
        `uvm_fatal("CONFIG","cannot get() in env")
    
    agnth = agent_top::type_id::create("agnth",this);
    sbrh = cpu_scoreboard::type_id::create("sbrh",this);

    uvm_config_db #(riscv_config)::set(this,"agnth","cfg",cfgh);
endfunction

function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    agnth.monh.ap.connect(sbrh.monitor_imp);
    agnth.drvh.item_ap.connect(sbrh.seqitem_imp);
endfunction

endclass