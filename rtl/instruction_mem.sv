module instruction_mem (
    input  logic        clk,
    input  logic        reset,
    input  logic        cs_n,       // Active Low Chip Select
    input  logic        we_n,       // Active Low Write Enable
    input  logic        flush_fetch,
    input  logic [31:0] address,
    input  logic [31:0] write_inst,
    output logic [31:0] instruction,
    output logic [31:0] instr_pc
);

    // 1MB Memory: 2^20 entries of 8 bits (byte-addressable)
    logic [7:0] mem [0:1048575];

    // Synchronous Write Logic (Program Loading)
    // Only happens if Chip is Selected AND Write is Enabled (cs_n=0, we_n=0)
    always_ff @(posedge clk) begin
        if (!cs_n && !we_n) begin
            // Ensure address is within 1MB range and word-aligned
            if (address <= 1048572 && (address[1:0] == 2'b00)) begin 
                mem[address + 0] <= write_inst[7:0];
                mem[address + 1] <= write_inst[15:8];
                mem[address + 2] <= write_inst[23:16];
                mem[address + 3] <= write_inst[31:24];
            end
        end
    end

    // Sequential Read Logic (Instruction Fetch)
    // Capture the instruction and its fetch PC together so PC-relative
    // control flow is based on the aligned instruction address.
    always_ff @(posedge clk) begin
        if (reset) begin
            instruction <= 32'h00000013; // RISC-V NOP (addi x0, x0, 0)
            instr_pc    <= 32'h00000000;
        end
        else if (!cs_n && we_n) begin
            if (flush_fetch) begin
                instruction <= 32'h00000013;
                instr_pc    <= address;
            end
            else if (address <= 1048572 && (address[1:0] == 2'b00)) begin
                instruction <= { mem[address + 3],
                                 mem[address + 2],
                                 mem[address + 1],
                                 mem[address + 0] };
                instr_pc    <= address;
            end
            else begin
                instruction <= 32'h00000013; // NOP on out-of-bounds
                instr_pc    <= address;
            end
        end
        else begin
            instruction <= 32'h00000013;
            instr_pc    <= 32'h00000000;
        end
    end

endmodule
