module fpga_frame #(
    parameter integer DEBOUNCE_CYCLES = 1000000, // 20 ms @ 50 MHz
    parameter integer SEG_SCAN_DIV    = 50000    // 1 kHz digit scan @ 50 MHz
) (  // DO NOT REMOVE IO PORTS
    input wire CLK_50MHZ,  //MHz
    input wire RESET,

    input wire KEY1,
    input wire KEY2,
    input wire KEY3,
    input wire KEY4,

    output wire LED0,
    output wire LED1,
    output wire LED2,
    output wire LED3,

    // which 7 segment to choose
    output wire SEL0,
    output wire SEL1,
    output wire SEL2,
    output wire SEL3,
    output wire SEL4,
    output wire SEL5,

    // which segment to choose       --- A ---
    output wire DIG0,  // A         |         |
    output wire DIG1,  // B         F         B
    output wire DIG2,  // C         |         |
    output wire DIG3,  // D          --- G ---
    output wire DIG4,  // E         |         |
    output wire DIG5,  // F         E         C
    output wire DIG6,  // G         |         |
    output wire DIG7   // DP         --- D ---   .DP.
);

    localparam [7:0] INIT_DUTY = 8'd128;
    localparam [7:0] DUTY_STEP = 8'd16;

    // ---------------------------------------------------------
    // Reset Synchronizer (async assert, sync deassert, active-LOW)
    // ---------------------------------------------------------
    reg [1:0] rst_sync;
    always @(posedge CLK_50MHZ or negedge RESET) begin
        if (!RESET) begin
            rst_sync <= 2'b00;
        end else begin
            rst_sync <= {rst_sync[0], 1'b1};
        end
    end
    wire arst_ni = rst_sync[1];

    // ---------------------------------------------------------
    // Button Debouncing (KEY1, KEY2, KEY3; KEY4 unused)
    // ---------------------------------------------------------
    wire key1_press;
    wire key2_press;
    wire key3_press;

    key_debounce #(
        .CNT_MAX(DEBOUNCE_CYCLES)
    ) u_deb_key1 (
        .clk_i         (CLK_50MHZ),
        .arst_ni       (arst_ni),
        .key_ni        (KEY1),
        .press_pulse_o (key1_press)
    );

    key_debounce #(
        .CNT_MAX(DEBOUNCE_CYCLES)
    ) u_deb_key2 (
        .clk_i         (CLK_50MHZ),
        .arst_ni       (arst_ni),
        .key_ni        (KEY2),
        .press_pulse_o (key2_press)
    );

    key_debounce #(
        .CNT_MAX(DEBOUNCE_CYCLES)
    ) u_deb_key3 (
        .clk_i         (CLK_50MHZ),
        .arst_ni       (arst_ni),
        .key_ni        (KEY3),
        .press_pulse_o (key3_press)
    );

    // ---------------------------------------------------------
    // Channel & Duty Control FSM -> pwm_top Register Interface
    // ---------------------------------------------------------
    localparam [2:0]
        ST_INIT_EN  = 3'd0,
        ST_INIT_CH0 = 3'd1,
        ST_INIT_CH1 = 3'd2,
        ST_INIT_CH2 = 3'd3,
        ST_INIT_CH3 = 3'd4,
        ST_IDLE     = 3'd5;

    reg [2:0] state;
    reg [1:0] current_ch;
    reg [7:0] duty_cache [0:3];

    reg [3:0] addr_r;
    reg [7:0] wdata_r;
    reg       wen_r;

    wire [7:0] rdata_unused;
    wire [3:0] pwm_out;

    always @(posedge CLK_50MHZ or negedge arst_ni) begin
        if (!arst_ni) begin
            state         <= ST_INIT_EN;
            current_ch    <= 2'd0;
            duty_cache[0] <= INIT_DUTY;
            duty_cache[1] <= INIT_DUTY;
            duty_cache[2] <= INIT_DUTY;
            duty_cache[3] <= INIT_DUTY;
            addr_r        <= 4'h0;
            wdata_r       <= 8'h00;
            wen_r         <= 1'b0;
        end else begin
            wen_r <= 1'b0;

            case (state)
                ST_INIT_EN: begin
                    addr_r  <= 4'h8;   // ADDR_ENABLE
                    wdata_r <= 8'h0F;  // Enable channels 0..3
                    wen_r   <= 1'b1;
                    state   <= ST_INIT_CH0;
                end
                ST_INIT_CH0: begin
                    addr_r  <= 4'h0;
                    wdata_r <= INIT_DUTY;
                    wen_r   <= 1'b1;
                    state   <= ST_INIT_CH1;
                end
                ST_INIT_CH1: begin
                    addr_r  <= 4'h1;
                    wdata_r <= INIT_DUTY;
                    wen_r   <= 1'b1;
                    state   <= ST_INIT_CH2;
                end
                ST_INIT_CH2: begin
                    addr_r  <= 4'h2;
                    wdata_r <= INIT_DUTY;
                    wen_r   <= 1'b1;
                    state   <= ST_INIT_CH3;
                end
                ST_INIT_CH3: begin
                    addr_r  <= 4'h3;
                    wdata_r <= INIT_DUTY;
                    wen_r   <= 1'b1;
                    state   <= ST_IDLE;
                end
                ST_IDLE: begin
                    if (key1_press) begin
                        current_ch <= current_ch + 2'd1;
                    end else if (key2_press) begin
                        // KEY2: decrease duty cycle (dimmer LED)
                        if (duty_cache[current_ch] >= DUTY_STEP) begin
                            duty_cache[current_ch] <= duty_cache[current_ch] - DUTY_STEP;
                            wdata_r                <= duty_cache[current_ch] - DUTY_STEP;
                        end else begin
                            duty_cache[current_ch] <= 8'd0;
                            wdata_r                <= 8'd0;
                        end
                        addr_r <= {2'b00, current_ch};
                        wen_r  <= 1'b1;
                    end else if (key3_press) begin
                        // KEY3: increase duty cycle (brighter LED)
                        if (duty_cache[current_ch] <= (8'd255 - DUTY_STEP)) begin
                            duty_cache[current_ch] <= duty_cache[current_ch] + DUTY_STEP;
                            wdata_r                <= duty_cache[current_ch] + DUTY_STEP;
                        end else begin
                            duty_cache[current_ch] <= 8'd255;
                            wdata_r                <= 8'd255;
                        end
                        addr_r <= {2'b00, current_ch};
                        wen_r  <= 1'b1;
                    end
                end
                default: begin
                    state <= ST_IDLE;
                end
            endcase
        end
    end

    // ---------------------------------------------------------
    // Instantiate PWM Controller DUT
    // ---------------------------------------------------------
    pwm_top #(
        .NUM_CHANNELS (4),
        .ADDR_WIDTH   (4),
        .DATA_WIDTH   (8),
        .RESOLUTION   (8)
    ) u_dut (
        .clk_i   (CLK_50MHZ),
        .arst_ni (arst_ni),
        .addr_i  (addr_r),
        .wdata_i (wdata_r),
        .wen_i   (wen_r),
        .rdata_o (rdata_unused),
        .pwm_o   (pwm_out)
    );

    // Map 4 PWM channels to active-HIGH LEDs
    assign LED0 = pwm_out[0];
    assign LED1 = pwm_out[1];
    assign LED2 = pwm_out[2];
    assign LED3 = pwm_out[3];

    // ---------------------------------------------------------
    // 7-Segment Display: "C<ch> <duty_decimal>" (e.g. "C0 128")
    // ---------------------------------------------------------
    wire [7:0] active_duty = duty_cache[current_ch];

    reg [3:0] bcd_hundreds;
    reg [3:0] bcd_tens;
    reg [3:0] bcd_ones;
    integer   idx;
    reg [19:0] shift_reg;

    always @(*) begin
        shift_reg = {12'd0, active_duty};
        for (idx = 0; idx < 8; idx = idx + 1) begin
            if (shift_reg[11:8] >= 4'd5)
                shift_reg[11:8] = shift_reg[11:8] + 4'd3;
            if (shift_reg[15:12] >= 4'd5)
                shift_reg[15:12] = shift_reg[15:12] + 4'd3;
            if (shift_reg[19:16] >= 4'd5)
                shift_reg[19:16] = shift_reg[19:16] + 4'd3;
            shift_reg = shift_reg << 1;
        end
        bcd_ones     = shift_reg[11:8];
        bcd_tens     = shift_reg[15:12];
        bcd_hundreds = shift_reg[19:16];
    end

    reg [15:0] scan_cnt;
    reg [2:0]  scan_idx;

    always @(posedge CLK_50MHZ or negedge arst_ni) begin
        if (!arst_ni) begin
            scan_cnt <= 16'd0;
            scan_idx <= 3'd0;
        end else begin
            if (scan_cnt >= (SEG_SCAN_DIV - 1)) begin
                scan_cnt <= 16'd0;
                if (scan_idx == 3'd5)
                    scan_idx <= 3'd0;
                else
                    scan_idx <= scan_idx + 3'd1;
            end else begin
                scan_cnt <= scan_cnt + 16'd1;
            end
        end
    end

    reg [5:0] sel_n;
    reg [4:0] char_code; // 0..9 = digits, 10 = 'C', 11 = blank

    always @(*) begin
        sel_n     = 6'b111111;
        char_code = 5'd11;
        case (scan_idx)
            3'd0: begin sel_n = 6'b111110; char_code = 5'd10; end // 'C'
            3'd1: begin sel_n = 6'b111101; char_code = {3'b000, current_ch}; end
            3'd2: begin sel_n = 6'b111011; char_code = 5'd11; end // blank
            3'd3: begin sel_n = 6'b110111; char_code = {1'b0, bcd_hundreds}; end
            3'd4: begin sel_n = 6'b101111; char_code = {1'b0, bcd_tens}; end
            3'd5: begin sel_n = 6'b011111; char_code = {1'b0, bcd_ones}; end
            default: begin sel_n = 6'b111111; char_code = 5'd11; end
        endcase
    end

    assign {SEL5, SEL4, SEL3, SEL2, SEL1, SEL0} = sel_n;

    // Active-LOW 7-segment decoder: {DP, G, F, E, D, C, B, A}
    reg [7:0] dig_n;
    always @(*) begin
        case (char_code)
            5'd0:    dig_n = 8'b11000000; // 0
            5'd1:    dig_n = 8'b11111001; // 1
            5'd2:    dig_n = 8'b10100100; // 2
            5'd3:    dig_n = 8'b10110000; // 3
            5'd4:    dig_n = 8'b10011001; // 4
            5'd5:    dig_n = 8'b10010010; // 5
            5'd6:    dig_n = 8'b10000010; // 6
            5'd7:    dig_n = 8'b11111000; // 7
            5'd8:    dig_n = 8'b10000000; // 8
            5'd9:    dig_n = 8'b10010000; // 9
            5'd10:   dig_n = 8'b11000110; // C
            default: dig_n = 8'b11111111; // blank
        endcase
    end

    assign {DIG7, DIG6, DIG5, DIG4, DIG3, DIG2, DIG1, DIG0} = dig_n;

endmodule


// -----------------------------------------------------------------------------
// Active-LOW Push-Button Debouncer & Single-Cycle Press Pulse Generator
// -----------------------------------------------------------------------------
module key_debounce #(
    parameter integer CNT_MAX = 1000000
) (
    input  wire clk_i,
    input  wire arst_ni,
    input  wire key_ni,
    output reg  press_pulse_o
);
    reg [1:0]  sync_r;
    reg        stable_r;
    reg        prev_stable_r;
    reg [19:0] cnt_r;

    always @(posedge clk_i or negedge arst_ni) begin
        if (!arst_ni) begin
            sync_r        <= 2'b11;
            stable_r      <= 1'b1;
            prev_stable_r <= 1'b1;
            cnt_r         <= 20'd0;
            press_pulse_o <= 1'b0;
        end else begin
            sync_r        <= {sync_r[0], key_ni};
            prev_stable_r <= stable_r;
            press_pulse_o <= 1'b0;

            if (sync_r[1] == stable_r) begin
                cnt_r <= 20'd0;
            end else begin
                if (cnt_r >= (CNT_MAX - 1)) begin
                    stable_r <= sync_r[1];
                    cnt_r    <= 20'd0;
                end else begin
                    cnt_r <= cnt_r + 20'd1;
                end
            end

            // Falling edge on active-LOW stable button -> 1-cycle press pulse
            if (prev_stable_r == 1'b1 && stable_r == 1'b0) begin
                press_pulse_o <= 1'b1;
            end
        end
    end
endmodule
