module fpga_frame #(
    parameter integer DEBOUNCE_CYCLES = 1000000 // 20 ms @ 50 MHz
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

    // 7-segment display unused (active-LOW, tie HIGH = off)
    assign {SEL5, SEL4, SEL3, SEL2, SEL1, SEL0} = 6'b111111;
    assign {DIG7, DIG6, DIG5, DIG4, DIG3, DIG2, DIG1, DIG0} = 8'b11111111;

    // 20 ms button sampling & falling-edge press detection (active-LOW keys)
    reg [19:0] deb_cnt;
    reg [2:0]  key_prev;
    wire       deb_tick   = (deb_cnt == DEBOUNCE_CYCLES - 1);
    wire       key1_press = deb_tick &&  key_prev[0] && !KEY1;
    wire       key2_press = deb_tick &&  key_prev[1] && !KEY2;
    wire       key3_press = deb_tick &&  key_prev[2] && !KEY3;

    always @(posedge CLK_50MHZ or negedge RESET) begin
        if (!RESET) begin
            deb_cnt  <= 20'd0;
            key_prev <= 3'b111;
        end else if (deb_tick) begin
            deb_cnt  <= 20'd0;
            key_prev <= {KEY3, KEY2, KEY1};
        end else begin
            deb_cnt <= deb_cnt + 20'd1;
        end
    end

    // Channel & duty cycle control -> pwm_top register writes
    reg [2:0] step;
    reg [1:0] current_ch;
    reg [7:0] duty [0:3];
    reg [3:0] addr;
    reg [7:0] wdata;
    reg       wen;

    wire [7:0] next_duty_down = (duty[current_ch] >= 8'd16)  ? (duty[current_ch] - 8'd16) : 8'd0;
    wire [7:0] next_duty_up   = (duty[current_ch] <= 8'd239) ? (duty[current_ch] + 8'd16) : 8'd255;

    always @(posedge CLK_50MHZ or negedge RESET) begin
        if (!RESET) begin
            step       <= 3'd0;
            current_ch <= 2'd0;
            duty[0]    <= 8'd128;
            duty[1]    <= 8'd128;
            duty[2]    <= 8'd128;
            duty[3]    <= 8'd128;
            addr       <= 4'h0;
            wdata      <= 8'd0;
            wen        <= 1'b0;
        end else begin
            wen <= 1'b0;

            if (step == 3'd0) begin
                addr  <= 4'h8;  // enable channels 0..3
                wdata <= 8'h0F;
                wen   <= 1'b1;
                step  <= 3'd1;
            end else if (step <= 3'd4) begin
                addr  <= {2'b00, step[1:0] - 2'd1};
                wdata <= 8'd128;
                wen   <= 1'b1;
                step  <= step + 3'd1;
            end else if (key1_press) begin
                current_ch <= current_ch + 2'd1;
            end else if (key2_press) begin
                duty[current_ch] <= next_duty_down;
                addr             <= {2'b00, current_ch};
                wdata            <= next_duty_down;
                wen              <= 1'b1;
            end else if (key3_press) begin
                duty[current_ch] <= next_duty_up;
                addr             <= {2'b00, current_ch};
                wdata            <= next_duty_up;
                wen              <= 1'b1;
            end
        end
    end

    // Instantiate PWM controller DUT
    wire [7:0] rdata_unused;
    wire [3:0] pwm_out;

    pwm_top #(
        .NUM_CHANNELS (4),
        .ADDR_WIDTH   (4),
        .DATA_WIDTH   (8),
        .RESOLUTION   (8)
    ) u_dut (
        .clk_i   (CLK_50MHZ),
        .arst_ni (RESET),
        .addr_i  (addr),
        .wdata_i (wdata),
        .wen_i   (wen),
        .rdata_o (rdata_unused),
        .pwm_o   (pwm_out)
    );

    assign {LED3, LED2, LED1, LED0} = pwm_out;

endmodule
