module fpga_frame (  // DO NOT REMOVE IO PORTS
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

  // Instantiate your DUT here:
  basic u_dut (
      .i(KEY1),
      .o(LED0)
  );

endmodule
