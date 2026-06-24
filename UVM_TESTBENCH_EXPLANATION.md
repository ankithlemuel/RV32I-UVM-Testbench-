# RISC-V UVM Testbench Explanation

**Audience:** Professors familiar with RISC-V architecture but not UVM (Universal Verification Methodology)

---

## Overview: What is UVM?

UVM is a **framework for automated verification** of hardware designs. Think of it as a structured way to:
1. **Generate test stimuli** (instructions, data)
2. **Drive those stimuli into the DUT** (Device Under Test—your RISC-V core)
3. **Monitor the DUT's behavior** (capture results)
4. **Verify correctness** (compare expected vs. actual results)

Instead of manually writing test cases, UVM provides reusable components that work together in a controlled hierarchy.

---

## High-Level Testbench Architecture

```
┌─────────────────────────────────────────────────────┐
│                  riscv_base_test                    │
│  (Top-level test: controls which sequence to run)   │
└────────────────┬────────────────────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────────────────────┐
│                   cpu_env                           │
│  (Environment: contains all verification components)│
│  ┌──────────────────────┐   ┌──────────────────┐   │
│  │   agent_top          │   │  cpu_scoreboard  │   │
│  │ ┌────────────────┐   │   │                  │   │
│  │ │ sequencer      │   │   │ (Predicts expected
│  │ │ driver         │   │   │  results & checks)
│  │ │ monitor        │   │   │                  │   │
│  │ └────────────────┘   │   └──────────────────┘   │
│  └──────────────────────┘                          │
└─────────────────────────────────────────────────────┘
                 │
                 ▼
        ┌─────────────────┐
        │   RISC-V Core   │
        │   (Your DUT)    │
        └─────────────────┘
```

---

## Component Breakdown: The Building Blocks

### 1. **Transaction (cpu_seq_item)**
A transaction is a **data packet representing one instruction**.

```systemverilog
class cpu_seq_item extends uvm_sequence_item;
  rand logic [6:0]  opcode;      // RISC-V opcode
  rand logic [4:0]  rs1, rs2, rd; // Register indices
  rand logic [11:0] imm;          // Immediate value
  rand logic [2:0]  funct3;       // Function modifier
  rand logic [6:0]  funct7;       // Function modifier
  rand instr_type_e instr_type;   // ALU_R, LOAD, BRANCH, etc.
  
  logic [31:0] rs1_val;           // Operand values (captured by driver)
  logic [31:0] rs2_val;
```

**Analogy:** Think of this as a "test case card" that specifies:
- Which instruction to execute
- What register values to use
- What the expected result should be

### 2. **Sequencer & Sequences**
The **sequencer** creates a stream of transactions. A **sequence** defines which instructions to generate.

```systemverilog
// Sequence: a generator that creates instruction streams
class cpu_program_seq_base extends uvm_sequence #(cpu_program_item);
  task begin_program();
    // Initialize
    start_item(prog_item);  // Signal: ready to generate items
  endtask
  
  function cpu_seq_item new_instr(string prefix);
    // Factory: create a new instruction transaction
    item = cpu_seq_item::type_id::create(...);
    return item;
  endfunction
```

**Analogy:** The sequencer is like an **instruction compiler** that:
- Takes a description of what test you want to run
- Generates randomized RISC-V instructions
- Verifies constraints (e.g., register indices are valid 0-31)

Examples of your sequences:
- `alu_corner_stress_seq` → Tests ALU corner cases (min/max values, zero, negative)
- `memory_lane_stress_seq` → Tests memory operations with various alignments
- `branch_control_test` → Tests branching logic
- `long_dependency_stress_seq` → Tests instructions with register dependencies

### 3. **Driver (cpu_driver)**
The driver **loads instructions into memory and executes them**.

```systemverilog
task drive_program(cpu_program_item prog_item);
  // 1. Build the program image
  build_program_image(prog_item, program_items, program_words);
  
  // 2. Write instructions to instruction memory via backdoor
  foreach (program_words[idx])
    deposit_imem_word(idx * 4, program_words[idx]);
  
  // 3. Release reset and let CPU execute
  cfg.vif.driver_cb.reset <= 0;
  
  // 4. Wait for each instruction to retire
  for (retire_count = 0; retire_count < max_retire_count; retire_count++) begin
    if (current_pc == halt_pc) break;
    
    item_ap.write(program_items[current_idx].duplicate());
    wait_for_retire(program_items[current_idx].to_instr(), next_pc);
    current_pc = next_pc;
  end
endtask
```

**What it does:**
1. Takes a sequence of instructions (from sequencer)
2. Writes them to your instruction memory **directly** (backdoor access—faster than normal I/O)
3. Deasserts reset
4. Waits for each instruction to complete (retire)
5. Tracks the next PC for branch instructions

**Key insight:** The driver follows your CPU's **actual PC progression**:
- For sequential instructions: `PC += 4`
- For branches: `PC = instr_pc + branch_offset` (using the corrected PC logic you reviewed!)

### 4. **Monitor (cpu_monitor)**
The monitor **passively observes** the CPU's outputs and captures retirement transactions.

```systemverilog
task run_phase(uvm_phase phase);
  forever begin
    @(cfg.vif.monitor_cb);  // Wait for clock edge
    
    if (cfg.vif.reset) continue;  // Skip during reset
    
    if (!should_track_cycle()) continue;  // Skip NOPs
    
    // Capture the instruction's result
    txn = retire_txn::type_id::create("txn");
    txn.instr_word   = cfg.vif.instruction;
    txn.opcode       = cfg.vif.opcode;
    txn.rd           = cfg.vif.rd_sel;
    txn.wb_data      = cfg.vif.wb_data;         // Result written to register
    txn.mem_read     = cfg.vif.mem_read;        // Memory access signals
    txn.mem_write    = cfg.vif.mem_write;
    txn.pc_before    = cfg.vif.instr_pc;        // Branch address (the one you studied!)
    txn.pc_after     = cfg.vif.next_pc;         // Next PC after branch
    
    ap.write(txn);  // Send to scoreboard
  end
endtask
```

**What it does:**
1. Samples the CPU's outputs every clock cycle
2. Creates a transaction capturing the retired instruction's results
3. Filters out architectural NOPs and halt instructions
4. Sends all real transactions to the **scoreboard**

### 5. **Scoreboard (cpu_scoreboard)**
The scoreboard **predicts what should happen** and **compares with reality**.

```systemverilog
class cpu_scoreboard extends uvm_scoreboard;
  // Receives transactions from TWO sources:
  uvm_analysis_imp_monitor #(retire_txn, cpu_scoreboard) monitor_imp;  // from monitor
  uvm_analysis_imp_seqitem #(cpu_seq_item, cpu_scoreboard) seqitem_imp; // from driver
  
  function void write_monitor(retire_txn txn);
    // Compare expected result with actual CPU output
    logic [31:0] expected_alu_result;
    logic [31:0] actual_result = txn.wb_data;
    
    // Compute what we expect
    case (txn.opcode)
      7'b0110011: expected_alu_result = compute_rtype(txn);
      7'b0010011: expected_alu_result = compute_itype(txn);
      // ... other instruction types
    endcase
    
    // Compare!
    if (expected_alu_result !== actual_result) begin
      `uvm_error("SCOREBOARD", $sformatf(
        "Mismatch! Expected: 0x%08h, Got: 0x%08h",
        expected_alu_result, actual_result))
    end
  endfunction
endclass
```

**What it does:**
1. **Receives expected values** from the driver (what should happen)
2. **Receives actual values** from the monitor (what really happened)
3. **Compares them** and logs PASS/FAIL for each instruction
4. Tracks coverage: did we test all interesting corner cases?

---

## The Complete Flow: A Branch Instruction Example

Let's trace what happens when your testbench runs a **BEQ (branch if equal)** instruction:

### **Phase 1: Sequence Generation**
```
Test chooses: branch_control_test
  ↓
Sequence generates: BEQ x1, x2, 0x100
  (rs1=x1, rs2=x2, offset=0x100)
  ↓
Creates transaction with:
  opcode=0b1100011, funct3=0b000, rs1=1, rs2=2, imm=0x100
```

### **Phase 2: Driver Loads Program**
```
Driver writes instruction to imem[0x0] = 0x10...(BEQ encoding)
Driver deasserts reset
CPU starts fetching from address 0x0
  ↓
On clock 1:
  - instruction_mem outputs: instruction=BEQ, instr_pc=0x0
  - PC increments normally: address → 0x4
  - IF stage: pc_new=0x4 (would be next if no branch)
  ↓
On clock 2:
  - ID stage decodes BEQ: sets branch=1, and_out will determine if taken
  - instr_pc STILL = 0x0 (captured last cycle!)
  - address = 0x4 (has moved forward)
  ↓
On clock 3:
  - EX stage compares x1 vs x2
  - Computes: branch_target = instr_pc + imm = 0x0 + 0x100 = 0x100 ✓
  - (Without the instr_pc capture, it would compute 0x4 + 0x100 = 0x104 ✗)
  - Sets pc_next = branch_target
```

### **Phase 3: Monitor Captures Result**
```
cpu_monitor observes:
  instruction = BEQ encoding
  instr_pc = 0x0
  next_pc = 0x100  (or 0x4 if not taken)
  
Creates retire_txn:
  pc_before = 0x0
  pc_after = 0x100
  
Sends to scoreboard
```

### **Phase 4: Scoreboard Verifies**
```
Scoreboard received from driver:
  - Expected branch behavior based on constraints
  - Operand values (x1_val, x2_val)
  
Scoreboard received from monitor:
  - Actual branch taken/not taken
  - Actual next_pc
  
Comparison:
  if (x1_val == x2_val)
    expected_pc = 0x0 + 0x100
  else
    expected_pc = 0x4
    
  if (expected_pc == monitor.pc_after)
    PASS ✓
  else
    FAIL ✗ (logs error with details)
```

---

## Key UVM Concepts Mapped to Your Design

| UVM Concept | Your Implementation | RISC-V Analogy |
|---|---|---|
| **Transaction** | `cpu_seq_item` | One instruction to test |
| **Sequence** | `alu_corner_stress_seq`, etc. | A program (sequence of instructions) |
| **Sequencer** | `sequencer` | Program counter + instruction memory |
| **Driver** | `cpu_driver` | Instruction loader + execution controller |
| **Monitor** | `cpu_monitor` | Observation probe on CPU outputs |
| **Scoreboard** | `cpu_scoreboard` | Expected-vs-Actual comparator |
| **Virtual Interface** | `cpu_if` | Verilog signals mapped to testbench |
| **Config DB** | `riscv_config` | Shared configuration store |

---

## Why This Structure?

### 1. **Reusability**
- Write the driver/monitor **once**
- Create new test sequences **without modifying driver code**
- Same infrastructure tests ALU, memory, branches, etc.

### 2. **Stimulus Coverage**
- Constraints guarantee you test **legal RISC-V instructions**
- Randomization explores corner cases automatically
- Directed tests focus on specific scenarios (branch offsets, dependencies)

### 3. **Automation**
- No manual "expected result" calculation—scoreboard computes it
- Runs hundreds of thousands of test cases in simulation
- Generates coverage reports

### 4. **Debug Visibility**
- Each transaction is logged with full details
- Can replay failing tests
- Tracks which combinations were tested (coverage metrics)

---

## The Test Execution Flow

```
1. riscv_base_test::build_phase()
   ├─ Create cpu_env (environment with all components)
   ├─ Create riscv_config (configuration object)
   └─ Pass virtual interface to all components

2. riscv_base_test::run_phase()
   ├─ Choose which sequence to run (e.g., alu_corner_stress_seq)
   ├─ Start sequence on sequencer
   │
   ├─ Sequencer generates transactions (instructions)
   │  └─ Constraints ensure valid RISC-V encoding
   │
   ├─ Driver receives transactions
   │  ├─ Writes to instruction memory
   │  ├─ Controls reset
   │  └─ Tracks PC progression through CPU
   │
   ├─ CPU executes (parallel to driver/monitor)
   │
   ├─ Monitor samples outputs every cycle
   │  └─ Sends retire_txn to scoreboard
   │
   └─ Scoreboard compares
      ├─ Expected result (from driver's transaction)
      ├─ Actual result (from monitor's observation)
      └─ PASS/FAIL logged

3. Test ends
   └─ Generates report: X tests passed, Y failed, Z coverage %
```

---

## Why Your PC Logic Matters to the Testbench

Your **instr_pc vs. address** distinction (which you studied earlier) is **critical for branch verification**:

```
Without separate instr_pc:
  Branch target = address + offset = (instr_pc + 4) + offset
                = instr_pc + 4 + offset  ← WRONG (overshoot by 4)

With instr_pc capture:
  Branch target = instr_pc + offset    ← CORRECT
```

The scoreboard can only verify your branch logic is correct IF the monitor correctly reports:
- `txn.pc_before = instr_pc` (the branch instruction's address)
- `txn.pc_after = next_pc` (where execution actually went)

Your testbench design captures both, enabling precise verification.

---

## Summary

Your UVM testbench automates the verification of your RISC-V core by:

1. **Generating** randomized instruction sequences that respect RISC-V constraints
2. **Injecting** them into your CPU via the instruction memory
3. **Monitoring** the CPU's responses (writeback, memory operations, PC changes)
4. **Comparing** expected behavior (from instruction semantics) against actual behavior (from CPU outputs)
5. **Reporting** pass/fail for each instruction and overall coverage metrics

The modularity allows you to run different test scenarios (ALU corner cases, memory stress, branch control, register dependencies, etc.) without modifying the core testbench infrastructure.

