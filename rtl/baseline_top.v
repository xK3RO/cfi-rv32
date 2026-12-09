module baseline_top (
    input  wire       clk,
    output reg  [2:0] led = 0
);
    reg [3:0] reset_count = 0;
    wire resetn = &reset_count;
    always @(posedge clk) if (!resetn) reset_count <= reset_count + 1;
    wire mem_valid, mem_instr, trap;
    reg  mem_ready = 0;
    wire [31:0] mem_addr, mem_wdata;
    wire [3:0]  mem_wstrb;
    reg  [31:0] mem_rdata = 0;
    picorv32 cpu (
        .clk(clk), .resetn(resetn), .trap(trap),
        .mem_valid(mem_valid), .mem_instr(mem_instr), .mem_ready(mem_ready),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb), .mem_rdata(mem_rdata),
        .pcpi_wr(1'b0), .pcpi_rd(32'b0), .pcpi_wait(1'b0), .pcpi_ready(1'b0), .irq(32'b0)
    );
    reg [31:0] memory [0:1023];
    initial $readmemh("build/hello.hex", memory);
    always @(posedge clk) begin
        mem_ready <= 0;
        if (mem_valid && !mem_ready) begin
            mem_ready <= 1;
            if (mem_addr < 32'h0000_1000) begin
                mem_rdata <= memory[mem_addr[11:2]];
                if (mem_wstrb[0]) memory[mem_addr[11:2]][ 7: 0] <= mem_wdata[ 7: 0];
                if (mem_wstrb[1]) memory[mem_addr[11:2]][15: 8] <= mem_wdata[15: 8];
                if (mem_wstrb[2]) memory[mem_addr[11:2]][23:16] <= mem_wdata[23:16];
                if (mem_wstrb[3]) memory[mem_addr[11:2]][31:24] <= mem_wdata[31:24];
            end else if (mem_addr == 32'h1000_0000 && mem_wstrb != 0) begin
                led <= mem_wdata[2:0];
            end
        end
    end
endmodule
