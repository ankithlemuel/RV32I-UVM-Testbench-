// retire_txn.sv
class retire_txn extends uvm_sequence_item;
  `uvm_object_utils(retire_txn)

  // ── What instruction retired ───────────────────────────
  logic [31:0] instr_word;
  logic [6:0]  opcode;
  logic [2:0]  funct3;
  logic [6:0]  funct7;
  logic [4:0]  rd;
  logic [4:0]  rs1;
  logic [4:0]  rs2;

  // ── What result was produced ───────────────────────────
  logic [31:0] wb_data;      // actual value written to regfile
  logic        reg_write;    // did this instruction write a result

  // ── Memory operation fields ────────────────────────────
  logic        mem_read;     // was this a load
  logic        mem_write;    // was this a store
  logic [31:0] dmem_addr;    // effective address (ALU output)
  logic [31:0] dmem_wdata;   // data written to memory (SW)
  logic [31:0] dmem_rdata;   // data read from memory (LW)
  logic [3:0]  byte_enable;  // which bytes were accessed
  logic [2:0]  aluop;        // main control ALUOp
  logic [1:0]  memtoreg;     // writeback source select
  logic        alu_src;      // ALU operand B select
  logic        branch;       // branch control bit
  logic        mux_inp;      // JALR target select
  logic [3:0]  alu_ctrl;     // decoded ALU function
  logic [1:0]  wb_u_control; // U/J writeback sub-select
  logic        flush_fetch;  // redirect/flush event

  // ── PC observation ─────────────────────────────────────
  logic [31:0] pc_before;    // PC of this instruction
  logic [31:0] pc_after;     // PC of next instruction

  function new(string name = "retire_txn");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf(
      "instr=%08h pc=%08h op=%07b f3=%03b rd=x%02d wb=%08h | memR=%0b memW=%0b addr=%08h",
      instr_word, pc_before, opcode, funct3, rd,
      wb_data, mem_read, mem_write, dmem_addr
    );
  endfunction

endclass
