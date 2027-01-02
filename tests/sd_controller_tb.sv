// Test of the SD card controller with a simulated SD card and a simulated memory.
//
// The register sequence is the one used by the boot ROM and the drivers. The
// memory can be slow, to check that the controller pauses the card clock
// instead of losing data.

`timescale 1ns / 1ps

module IOBUF (output O, inout IO, input I, input T);
    assign IO = T ? 1'bz : I;
    assign O = IO;
endmodule

module sd_controller_tb;

reg clock = 0;
always #5 clock = !clock;
reg resetn = 0;

// ------ Registers

localparam ARG = 'h00, CMD = 'h04, RESP0 = 'h08, DATA_TIMEOUT = 'h18, CONTROL = 'h1c;
localparam CMD_TIMEOUT = 'h20, CLOCK_DIV = 'h24, RESET = 'h28, CAPABILITY = 'h30;
localparam CMD_STATUS = 'h34, DATA_STATUS = 'h3c, BLOCK_SIZE = 'h44, BLOCK_COUNT = 'h48;
localparam DMA_ADDR = 'h60, DMA_ADDR_HIGH = 'h64;

localparam DONE = 'h01, ANY_ERROR = 'h02, TIMEOUT = 'h04, CRC_ERROR = 'h08, FIFO_ERROR = 'h10;
localparam BUS_ERROR = 'h20;

localparam READ = 'h20, WRITE = 'h40, R1 = 'h19;

// ------ Controller

reg  [15:0] s_awaddr = 0, s_araddr = 0;
reg  [31:0] s_wdata = 0;
reg  s_awvalid = 0, s_wvalid = 0, s_arvalid = 0;
wire s_awready, s_wready, s_bvalid, s_arready, s_rvalid;
wire [31:0] s_rdata;

wire [31:0] m_awaddr, m_araddr, m_wdata;
wire [7:0]  m_awlen, m_arlen;
wire m_awvalid, m_wvalid, m_wlast, m_bready, m_arvalid, m_rready;
reg  m_awready = 0, m_wready = 0, m_bvalid = 0, m_arready = 0, m_rvalid = 0, m_rlast = 0;
reg  [1:0]  m_bresp = 0;
reg  [31:0] m_rdata = 0;

tri1 sdio_cmd;
tri1 [3:0] sdio_dat;
wire sdio_clk;

sdc_controller #(.sdio_card_detect_level(0)) dut (
    .async_resetn(resetn), .clock(clock),
    .s_axi_awaddr(s_awaddr), .s_axi_awvalid(s_awvalid), .s_axi_awready(s_awready),
    .s_axi_wdata(s_wdata), .s_axi_wvalid(s_wvalid), .s_axi_wready(s_wready),
    .s_axi_bresp(), .s_axi_bvalid(s_bvalid), .s_axi_bready(1'b1),
    .s_axi_araddr(s_araddr), .s_axi_arvalid(s_arvalid), .s_axi_arready(s_arready),
    .s_axi_rdata(s_rdata), .s_axi_rresp(), .s_axi_rvalid(s_rvalid), .s_axi_rready(1'b1),
    .m_axi_awaddr(m_awaddr), .m_axi_awlen(m_awlen), .m_axi_awvalid(m_awvalid), .m_axi_awready(m_awready),
    .m_axi_wdata(m_wdata), .m_axi_wlast(m_wlast), .m_axi_wvalid(m_wvalid), .m_axi_wready(m_wready),
    .m_axi_bresp(m_bresp), .m_axi_bvalid(m_bvalid), .m_axi_bready(m_bready),
    .m_axi_araddr(m_araddr), .m_axi_arlen(m_arlen), .m_axi_arvalid(m_arvalid), .m_axi_arready(m_arready),
    .m_axi_rdata(m_rdata), .m_axi_rlast(m_rlast), .m_axi_rresp(2'b00), .m_axi_rvalid(m_rvalid), .m_axi_rready(m_rready),
    .sdio_cmd(sdio_cmd), .sdio_dat(sdio_dat), .sdio_clk(sdio_clk), .sdio_reset(), .sdio_cd(1'b0),
    .interrupt()
);

integer failed = 0;

task check(input ok, input [8*60-1:0] what);
    if (!ok) begin
        $display("  FAIL: %0s (time %0t)", what, $time);
        failed = failed + 1;
    end
endtask

// ------ Memory: 64 KB, repeated over the address space

reg [7:0] mem [0:65535];
integer stall = 0;          // clock cycles before each burst
reg bad_response = 0;

reg [31:0] wa, ra;
integer wlen, wi, rlen, ri, k;

always begin : memory_write
    @(posedge clock);
    if (m_awvalid) begin
        repeat (stall) @(posedge clock);
        wa = m_awaddr; wlen = m_awlen;
        check(wa[11:0] + (wlen + 1) * 4 <= 4096, "write burst crosses a 4 KB boundary");
        m_awready <= 1; @(posedge clock); m_awready <= 0;
        for (wi = 0; wi <= wlen; wi = wi + 1) begin
            m_wready <= 1;
            @(posedge clock);
            while (!m_wvalid) @(posedge clock);
            for (k = 0; k < 4; k = k + 1) mem[(wa + wi * 4 + k) & 16'hffff] = m_wdata[k*8 +: 8];
            check(m_wlast == (wi == wlen), "WLAST in the wrong place");
            m_wready <= 0;
            if (wi % 5 == 0) @(posedge clock);
        end
        repeat (3) @(posedge clock);
        m_bresp <= bad_response ? 2'b10 : 2'b00;
        m_bvalid <= 1; @(posedge clock);
        while (!m_bready) @(posedge clock);
        m_bvalid <= 0;
        @(posedge clock);
    end
end

always begin : memory_read
    @(posedge clock);
    if (m_arvalid) begin
        repeat (stall) @(posedge clock);
        ra = m_araddr; rlen = m_arlen;
        check(ra[11:0] + (rlen + 1) * 4 <= 4096, "read burst crosses a 4 KB boundary");
        m_arready <= 1; @(posedge clock); m_arready <= 0;
        for (ri = 0; ri <= rlen; ri = ri + 1) begin
            m_rdata <= {mem[(ra+ri*4+3) & 16'hffff], mem[(ra+ri*4+2) & 16'hffff],
                        mem[(ra+ri*4+1) & 16'hffff], mem[(ra+ri*4) & 16'hffff]};
            m_rlast <= ri == rlen;
            m_rvalid <= 1;
            @(posedge clock);
            while (!m_rready) @(posedge clock);
            m_rvalid <= 0;
            if (ri % 5 == 0) @(posedge clock);
        end
        m_rlast <= 0;
        @(posedge clock);
    end
end

// ------ SD card

reg [7:0] card [0:65535];
reg card_present = 1;
reg bad_crc = 0;            // corrupt the data CRC of reads, or refuse written blocks
reg wide = 1;               // 4 data lines
reg high_speed = 0;
integer card_blocks = 1;
integer card_crc_errors = 0;

reg cmd_out = 1, cmd_oe = 0;
reg [3:0] dat_out = 15, dat_oe = 0;
assign sdio_cmd = cmd_oe ? cmd_out : 1'bz;
genvar g;
generate for (g = 0; g < 4; g = g + 1) assign sdio_dat[g] = dat_oe[g] ? dat_out[g] : 1'bz; endgenerate

// Cards change their outputs after the falling edge, or after the rising edge at high speed
task card_clock;
    if (high_speed) begin @(posedge sdio_clk); #12; end
    else begin @(negedge sdio_clk); #10; end
endtask

function [6:0] crc7(input [6:0] c, input b);
    crc7 = {c[5:3], c[2] ^ b ^ c[6], c[1:0], b ^ c[6]};
endfunction
function [15:0] crc16(input [15:0] c, input b);
    crc16 = {c[14:12], c[11] ^ b ^ c[15], c[10:5], c[4] ^ b ^ c[15], c[3:0], b ^ c[15]};
endfunction

reg [47:0] request;
reg [47:0] reply;
reg [6:0]  c7;
integer i;
event start_read, start_write;
reg [31:0] card_addr;

always begin : card_commands
    @(posedge sdio_clk);
    if (sdio_cmd === 0 && !cmd_oe) begin
        request = 0;
        for (i = 46; i >= 0; i = i - 1) begin @(posedge sdio_clk); request[i] = sdio_cmd; end
        c7 = 0;
        for (i = 47; i >= 8; i = i - 1) c7 = crc7(c7, request[i]);
        check(request[46] && request[0] && c7 == request[7:1], "bad command from the controller");
        if (card_present && request[45:40] != 0) begin
            reply = {2'b00, request[45:40], 32'h00000900, 8'h01};
            c7 = 0;
            for (i = 47; i >= 8; i = i - 1) c7 = crc7(c7, reply[i]);
            reply[7:1] = c7;
            repeat (4) card_clock;
            for (i = 47; i >= 0; i = i - 1) begin card_clock; cmd_oe = 1; cmd_out = reply[i]; end
            card_clock; cmd_oe = 0;
            card_addr = request[39:8] * 512;
            if (request[45:40] == 17 || request[45:40] == 18) -> start_read;
            if (request[45:40] == 24 || request[45:40] == 25) -> start_write;
        end
    end
end

reg [15:0] rcrc [0:3];
integer rb, rn, rl;
reg [7:0] rbyte;
integer bits;

always begin : card_read
    @(start_read);
    bits = wide ? 1024 : 4096;
    for (rb = 0; rb < card_blocks; rb = rb + 1) begin
        repeat (8) card_clock;
        for (rl = 0; rl < 4; rl = rl + 1) rcrc[rl] = 0;
        card_clock; dat_oe = wide ? 15 : 1; dat_out = 0;
        for (rn = 0; rn < bits; rn = rn + 1) begin
            card_clock;
            if (wide) begin
                rbyte = card[(card_addr + rb * 512 + rn / 2) & 16'hffff];
                dat_out = rn % 2 ? rbyte[3:0] : rbyte[7:4];
            end else begin
                rbyte = card[(card_addr + rb * 512 + rn / 8) & 16'hffff];
                dat_out = {3'b111, rbyte[7 - rn % 8]};
            end
            for (rl = 0; rl < 4; rl = rl + 1) rcrc[rl] = crc16(rcrc[rl], dat_out[rl]);
        end
        if (bad_crc) rcrc[0] = rcrc[0] ^ 16'h0100;
        for (rn = 15; rn >= 0; rn = rn - 1) begin
            card_clock;
            dat_out = {rcrc[3][rn], rcrc[2][rn], rcrc[1][rn], rcrc[0][rn]};
        end
        card_clock; dat_out = 15;
        card_clock; dat_oe = 0;
    end
end

reg [15:0] wcrc [0:3];
reg [15:0] got [0:3];
reg [4:0] token;
integer wb, wn, wl;
reg block_ok;

always begin : card_write
    @(start_write);
    wb = 0;
    while (wb < card_blocks) begin
        @(posedge sdio_clk);
        while (sdio_dat[0] !== 0) @(posedge sdio_clk);
        for (wl = 0; wl < 4; wl = wl + 1) wcrc[wl] = 0;
        for (wn = 0; wn < (wide ? 1024 : 4096); wn = wn + 1) begin
            @(posedge sdio_clk);
            if (wide) begin
                if (wn % 2) card[(card_addr + wb * 512 + wn / 2) & 16'hffff][3:0] = sdio_dat;
                else card[(card_addr + wb * 512 + wn / 2) & 16'hffff][7:4] = sdio_dat;
            end else card[(card_addr + wb * 512 + wn / 8) & 16'hffff][7 - wn % 8] = sdio_dat[0];
            for (wl = 0; wl < 4; wl = wl + 1) wcrc[wl] = crc16(wcrc[wl], sdio_dat[wl]);
        end
        for (wn = 15; wn >= 0; wn = wn - 1) begin
            @(posedge sdio_clk);
            for (wl = 0; wl < 4; wl = wl + 1) got[wl][wn] = sdio_dat[wl];
        end
        block_ok = got[0] == wcrc[0] && (!wide || (got[1] == wcrc[1] && got[2] == wcrc[2] && got[3] == wcrc[3]));
        if (!block_ok) card_crc_errors = card_crc_errors + 1;
        @(posedge sdio_clk);
        token = block_ok && !bad_crc ? 5'b00101 : 5'b01011;
        repeat (2) card_clock;
        for (wn = 4; wn >= 0; wn = wn - 1) begin card_clock; dat_oe = 1; dat_out = {3'b111, token[wn]}; end
        for (wn = 0; wn < 40; wn = wn + 1) begin card_clock; dat_out = 4'b1110; end
        card_clock; dat_out = 15;
        card_clock; dat_oe = 0;
        wb = bad_crc ? card_blocks : wb + 1;
    end
end

// ------ Driver

task write_reg(input [15:0] addr, input [31:0] data);
    reg aw, w;
    begin
        aw = 0; w = 0;
        @(posedge clock);
        s_awaddr <= addr; s_wdata <= data; s_awvalid <= 1; s_wvalid <= 1;
        while (!aw || !w) begin
            @(posedge clock);
            if (s_awvalid && s_awready) begin aw = 1; s_awvalid <= 0; end
            if (s_wvalid && s_wready) begin w = 1; s_wvalid <= 0; end
        end
        while (!s_bvalid) @(posedge clock);
        @(posedge clock);
    end
endtask

task read_reg(input [15:0] addr, output [31:0] data);
    begin
        @(posedge clock);
        s_araddr <= addr; s_arvalid <= 1;
        @(posedge clock);
        while (!s_arready) @(posedge clock);
        s_arvalid <= 0;
        @(posedge clock);
        while (!s_rvalid) @(posedge clock);
        data = s_rdata;
        @(posedge clock);
    end
endtask

reg [31:0] value;

task wait_ready;
    begin value = 1; while (value != 0) read_reg(RESET, value); end
endtask

task controller_reset(input integer divider, input four_bit);
    begin
        write_reg(RESET, 1);
        value = 0;
        while (!value[0]) read_reg(RESET, value);
        write_reg(CLOCK_DIV, divider);
        write_reg(RESET, 0);
        wait_ready;
        write_reg(CONTROL, four_bit);
        wide = four_bit;
        high_speed = divider == 0;
        repeat (2000) @(posedge clock);
    end
endtask

task command(input [5:0] index, input [31:0] arg, input [7:0] flags, output [31:0] status);
    begin
        write_reg(CMD, {index, flags});
        write_reg(CMD_TIMEOUT, 2000);
        write_reg(ARG, arg);
        status = 0;
        while (status == 0) read_reg(CMD_STATUS, status);
        write_reg(CMD_STATUS, 0);
        wait_ready;
    end
endtask

task transfer(input is_write, input integer block, input integer blocks, input [31:0] addr, output [31:0] status);
    begin
        card_blocks = blocks;
        write_reg(DMA_ADDR, addr);
        // The drivers use one 64-bit store, which also writes the next register
        write_reg(DMA_ADDR_HIGH, 0);
        write_reg(BLOCK_SIZE, 511);
        write_reg(BLOCK_COUNT, blocks - 1);
        write_reg(DATA_TIMEOUT, 'hffffff);
        command(is_write ? (blocks > 1 ? 25 : 24) : (blocks > 1 ? 18 : 17), block, R1 | (is_write ? WRITE : READ), status);
        check(status == DONE, "data command was not accepted");
        status = 0;
        while (status == 0) read_reg(DATA_STATUS, status);
        write_reg(DATA_STATUS, 0);
        wait_ready;
    end
endtask

integer n, bad;
reg [31:0] status;

task test(input is_write, input integer blocks, input [31:0] addr, input integer memory_stall, input [8*60-1:0] name);
    integer start_failed;
    begin
        start_failed = failed;
        stall = memory_stall;
        for (n = 0; n < 65536; n = n + 1) begin
            mem[n] = is_write ? $random : 8'hee;
            card[n] = is_write ? 8'hee : $random;
        end
        card_crc_errors = 0;
        transfer(is_write, 2, blocks, addr, status);
        bad = 0;
        for (n = 0; n < blocks * 512; n = n + 1)
            if (mem[(addr + n) & 16'hffff] !== card[1024 + n]) bad = bad + 1;
        if (status != DONE) $display("  status %h", status);
        if (bad) $display("  %0d of %0d bytes differ", bad, blocks * 512);
        check(status == DONE, "transfer reported an error");
        check(bad == 0, "data differs");
        check(card_crc_errors == 0, "card received a bad CRC");
        // The bytes around the buffer must not change
        check(is_write || (mem[(addr - 1) & 16'hffff] === 8'hee && mem[(addr + blocks * 512) & 16'hffff] === 8'hee),
              "memory outside the buffer changed");
        $display("%0s %0s", failed == start_failed ? "ok  " : "FAIL", name);
        stall = 0;
        // Let the card finish, then start clean as the drivers do after an error
        repeat (20000) @(posedge clock);
        if (failed != start_failed) controller_reset(high_speed ? 0 : 1, wide);
    end
endtask

task expect_error(input is_write, input [31:0] bits, input [8*60-1:0] name);
    integer start_failed;
    begin
        start_failed = failed;
        transfer(is_write, 2, 1, 32'h80001000, status);
        check((status & (bits | ANY_ERROR)) == (bits | ANY_ERROR), "error was not reported");
        $display("%0s %0s (status %h)", failed == start_failed ? "ok  " : "FAIL", name, status);
        bad_crc = 0;
        bad_response = 0;
        repeat (20000) @(posedge clock);
        controller_reset(1, 1);
    end
endtask

initial begin
    repeat (20) @(posedge clock);
    resetn <= 1;
    repeat (20) @(posedge clock);
    controller_reset(1, 0);

    read_reg(CAPABILITY, value);
    check(value[1:0] == 2'b11, "capability register");

    command(13, 32'h12340000, R1, status);
    read_reg(RESP0, value);
    check(status == DONE && value == 32'h00000900, "command response");
    card_present = 0;
    command(13, 0, R1, status);
    check((status & (TIMEOUT | ANY_ERROR)) == (TIMEOUT | ANY_ERROR), "missing card was not reported");
    card_present = 1;
    $display("%0s commands", failed ? "FAIL" : "ok  ");
    controller_reset(1, 0);

    test(0, 2, 32'h80001000, 0, "read, 1 data line");
    test(1, 2, 32'h80001000, 0, "write, 1 data line");
    controller_reset(1, 1);
    test(0, 1, 32'h80001000, 0, "read 1 block, 25 MHz");
    test(0, 16, 32'h80001f04, 0, "read 16 blocks across 4 KB boundaries");
    test(1, 1, 32'h80001000, 0, "write 1 block, 25 MHz");
    test(1, 16, 32'h80001f04, 0, "write 16 blocks across 4 KB boundaries");
    test(0, 16, 32'h80001000, 10000, "read with slow memory, 100 us per burst");
    test(1, 16, 32'h80001000, 10000, "write with slow memory, 100 us per burst");
    controller_reset(0, 1);
    test(0, 16, 32'h80001000, 0, "read, 50 MHz");
    test(1, 16, 32'h80001000, 0, "write, 50 MHz");
    test(0, 16, 32'h80001000, 10000, "read with slow memory, 50 MHz");
    test(1, 16, 32'h80001000, 10000, "write with slow memory, 50 MHz");
    controller_reset(1, 1);

    bad_crc = 1;
    expect_error(0, CRC_ERROR, "read with a bad CRC is reported");
    bad_crc = 1;
    expect_error(1, CRC_ERROR, "refused write is reported");
    bad_response = 1;
    expect_error(0, BUS_ERROR, "memory error is reported");
    test(0, 2, 32'h80001000, 0, "read after errors");

    if (failed) $display("FAIL: %0d checks failed", failed);
    else $display("PASS: SD card controller");
    $finish;
end

initial begin
    #200000000;
    $display("FAIL: the simulation did not finish");
    $finish;
end

endmodule
