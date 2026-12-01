`timescale 1ns/1ps

module fpga_frame_tb;

    localparam int         BIT_NS = 1_000_000_000 / 9600; // 104,166 ns
    localparam logic [7:0] EXP [8] = '{"S", "h", "a", "w", "o", "n", 8'h0D, 8'h0A};

    logic CLK = 1'b0, RESET = 1'b1, KEY1 = 1'b1;
    logic TXD, LED0, LED1;
    int   n = 0, errors = 0;

    // TXD looped straight into RXD (no separate RXD signal needed)
    fpga_frame #(.DEB_TICKS(1)) dut (
        .CLK(CLK), .RESET(RESET), .KEY1(KEY1),
        .RXD(TXD), .TXD(TXD), .LED0(LED0), .LED1(LED1)
    );

    task automatic apply_reset();
        #1 RESET = 1'b0;
        #20 RESET = 1'b1;
    endtask

    task automatic start_clock();
        fork
            forever #10 CLK = ~CLK;
        join_none
    endtask

    // UART monitor: decode and check each byte + LED0 while sending
    initial forever begin
        logic [7:0] b;
        @(negedge TXD);
        if (LED0 !== 1'b0) begin
            $error("LED0 should be 0 while sending");
            errors++;
        end
        #(BIT_NS * 3 / 2);
        for (int i = 0; i < 8; i++) begin
            b[i] = TXD;
            #BIT_NS;
        end
        if (TXD !== 1'b1 || b !== EXP[n % 8]) begin
            $error("byte %0d: got %02h, exp %02h", n, b, EXP[n % 8]);
            errors++;
        end
        n++;
    end

    // Main test
    initial begin
        $dumpfile("fpga_frame.vcd");
        $dumpvars(0, fpga_frame_tb);

        apply_reset();
        #10;
        start_clock();
        #100;

        if (LED0 !== 1'b1) begin
            $error("LED0 should be 1 in idle");
            errors++;
        end

        KEY1 = 1'b0;  #200;  KEY1 = 1'b1;   // press KEY1

        @(posedge LED1);
        #200_000;                            // let the last stop bit finish

        if (LED0 !== 1'b1 || LED1 !== 1'b1) begin
            $error("end state: LED0=%b LED1=%b (exp 1,1)", LED0, LED1);
            errors++;
        end

        if (n == 8 && errors == 0) $display("PASS");
        else                       $fatal(1, "FAIL: %0d bytes, %0d errors", n, errors);
        $finish;
    end

    // Watchdog
    initial begin
        #20_000_000;
        $fatal(1, "TIMEOUT");
    end

endmodule
