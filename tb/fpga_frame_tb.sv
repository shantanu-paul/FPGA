`timescale 1ns/1ps

module fpga_frame_tb;

    // Real 50 MHz clock and real 9600 baud (1,000,000,000 / 9600 = 104,166 ns/bit)
    localparam int CLK_FREQ_HZ = 50_000_000;
    localparam int BAUD_RATE   = 9600;
    localparam int DEB_TICKS   = 1; // 20 ns debounce in sim (real FPGA uses 20 ms)

    logic CLK   = 1'b0;
    logic RESET = 1'b1;
    logic KEY1  = 1'b1;
    logic RXD;
    logic TXD;
    logic LED0;
    logic LED1;

    // Loopback TXD -> RXD so you can see RXD in the waveform and decode bytes
    assign RXD = TXD;

    fpga_frame #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE),
        .DEB_TICKS   (DEB_TICKS)
    ) dut (
        .CLK   (CLK),
        .RESET (RESET),
        .KEY1  (KEY1),
        .RXD   (RXD),
        .TXD   (TXD),
        .LED0  (LED0),
        .LED1  (LED1)
    );

    // -----------------------------------------------------
    // Tasks: apply_reset() and start_clock()
    // -----------------------------------------------------
    task automatic apply_reset();
        #1 RESET = 1'b0;
        #20 RESET = 1'b1;
    endtask

    task automatic start_clock();
        fork
            forever #10 CLK = ~CLK; // 50 MHz (20 ns period)
        join_none
    endtask

    // -----------------------------------------------------
    // UART RX Monitor: decodes RXD @ 9600 baud (104,166 ns/bit)
    // -----------------------------------------------------
    localparam int BIT_NS = 1_000_000_000 / BAUD_RATE; // 104,166 ns
    byte rx_buf[$];

    initial begin : uart_rx_monitor
        logic [7:0] rx_byte;
        forever begin
            @(negedge RXD);              // Wait for start bit
            #(BIT_NS + (BIT_NS / 2));    // Jump to middle of bit 0
            for (int b = 0; b < 8; b++) begin
                rx_byte[b] = RXD;
                #BIT_NS;
            end
            // Now in middle of stop bit
            if (RXD !== 1'b1) begin
                $display("[%0t ns] UART FRAMING ERROR!", $time);
            end else begin
                rx_buf.push_back(rx_byte);
                if (rx_byte >= 8'h20 && rx_byte <= 8'h7E)
                    $display("[%0t ns] UART RX: '%c' (0x%02h)", $time, rx_byte, rx_byte);
                else
                    $display("[%0t ns] UART RX: 0x%02h", $time, rx_byte);
            end
        end
    end

    // -----------------------------------------------------
    // Main Test Sequence
    // -----------------------------------------------------
    initial begin
        $dumpfile("fpga_frame.vcd");
        $dumpvars(0, fpga_frame_tb);

        // 1. Apply reset first, wait 10 ns, then start clock
        apply_reset();
        #10;
        start_clock();

        // Wait a couple clocks in idle (LED0 should be 1)
        #100;
        $display("[%0t ns] Idle check: LED0=%b (expected 1)", $time, LED0);

        // 2. Press KEY1 (active-low)
        $display("[%0t ns] Pressing KEY1...", $time);
        KEY1 = 1'b0;
        #200;
        KEY1 = 1'b1;

        // 3. Wait for all 8 bytes ("Shawon\r\n") at real 9600 baud (~9.2 ms)
        @(posedge LED1);
        #200_000;

        $display("[%0t ns] Done: LED0=%b (idle), LED1=%b, received %0d bytes",
                 $time, LED0, LED1, rx_buf.size());
        $finish;
    end

endmodule
