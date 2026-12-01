// =============================================================================
// UART 9600 8N1 Transmitter for Spartan-6 (xc6slx16-ftg256-2)
// Module: fpga_frame
// Sends "Shawon\r\n" over USB UART (CP2102GM, TXD = D12) on KEY1 press.
// Baud rate: 9600 bps -> 1 bit = 1,000,000,000 ns / 9600 = 104,166.7 ns
// At 50 MHz (20 ns/clk): 50,000,000 / 9600 = 5208 clocks per bit.
// =============================================================================

module fpga_frame #(
    parameter int CLK_FREQ_HZ = 50_000_000,
    parameter int BAUD_RATE   = 9600,
    parameter int DEBOUNCE_MS = 20,
    parameter int DEB_TICKS   = (CLK_FREQ_HZ / 1000) * DEBOUNCE_MS
)(
    input  logic CLK,
    input  logic RESET,  // Active-low reset (L3)
    input  logic KEY1,   // Active-low send button (C3)
    input  logic RXD,    // FPGA UART RX <- CP2102GM TX (C11)
    output logic TXD,    // FPGA UART TX -> CP2102GM RX (D12)
    output logic LED0,   // ON when idle, OFF while sending (P4)
    output logic LED1    // Toggles each time a message finishes sending (N5)
);

    localparam logic [19:0] DEB_MAX      = DEB_TICKS - 1;
    localparam logic [12:0] CLKS_PER_BIT = (CLK_FREQ_HZ / BAUD_RATE) - 1; // 5207 (5208 clks = 104,160 ns)

    // -----------------------------------------------------
    // 1. 9600 Hz Baud Tick
    // -----------------------------------------------------
    logic [12:0] div_cnt;
    wire         baud_tick = (div_cnt == CLKS_PER_BIT); // 1-cycle pulse every 5208 clocks (104,160 ns)

    always_ff @(posedge CLK or negedge RESET) begin
        if (!RESET) begin
            div_cnt <= 13'd0;
        end else begin
            div_cnt <= baud_tick ? 13'd0 : (div_cnt + 13'd1);
        end
    end

    // -----------------------------------------------------
    // 2. Active-Low KEY1 Synchronizer, Debouncer & Edge Detect
    // -----------------------------------------------------
    logic        key_sync0, key_sync1;
    logic        key_deb, key_prev;
    logic [19:0] deb_cnt;
    logic        send_trigger;

    always_ff @(posedge CLK or negedge RESET) begin
        if (!RESET) begin
            key_sync0 <= 1'b1;
            key_sync1 <= 1'b1;
            key_deb   <= 1'b1;
            key_prev  <= 1'b1;
            deb_cnt   <= 20'd0;
        end else begin
            key_sync0 <= KEY1;
            key_sync1 <= key_sync0;
            key_prev  <= key_deb;

            if (key_sync1 == key_deb) begin
                deb_cnt <= 20'd0;
            end else if (deb_cnt == DEB_MAX) begin
                key_deb <= key_sync1;
                deb_cnt <= 20'd0;
            end else begin
                deb_cnt <= deb_cnt + 20'd1;
            end
        end
    end

    // Falling edge (1 -> 0) = KEY1 pressed
    assign send_trigger = key_prev & ~key_deb;

    // -----------------------------------------------------
    // 3. Message ROM: "Shawon\r\n" (8 bytes)
    // -----------------------------------------------------
    function automatic logic [7:0] msg_char(input logic [2:0] idx);
        case (idx)
            3'd0:    return 8'h53; // 'S'
            3'd1:    return 8'h68; // 'h'
            3'd2:    return 8'h61; // 'a'
            3'd3:    return 8'h77; // 'w'
            3'd4:    return 8'h6F; // 'o'
            3'd5:    return 8'h6E; // 'n'
            3'd6:    return 8'h0D; // '\r'
            3'd7:    return 8'h0A; // '\n'
            default: return 8'h0A;
        endcase
    endfunction

    // -----------------------------------------------------
    // 4. UART 8N1 Transmitter (driven by baud_tick @ 9600 Hz)
    // -----------------------------------------------------
    logic       sending;
    logic [2:0] char_idx; // wraps 7 -> 0 for free
    logic [3:0] bit_idx;
    wire  [9:0] frame = {1'b1, msg_char(char_idx), 1'b0}; // stop, data, start

    assign LED0 = ~sending;

    always_ff @(posedge CLK or negedge RESET) begin
        if (!RESET) begin
            sending  <= 1'b0;
            char_idx <= 3'd0;
            bit_idx  <= 4'd0;
            TXD      <= 1'b1; // UART idle high
            LED1     <= 1'b0;
        end else if (!sending) begin
            if (send_trigger) begin
                sending <= 1'b1;
            end
        end else if (baud_tick) begin
            TXD <= frame[bit_idx];
            if (bit_idx == 4'd9) begin
                bit_idx  <= 4'd0;
                char_idx <= char_idx + 3'd1;
                if (char_idx == 3'd7) begin
                    sending <= 1'b0;
                    LED1    <= ~LED1;
                end
            end else begin
                bit_idx <= bit_idx + 4'd1;
            end
        end
    end

endmodule
