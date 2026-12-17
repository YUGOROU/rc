module blinky (
    input  clk,        // 27 MHz oscillator, pin 45
    output led         // user LED, pin 10
);

    // 27 MHz / 2^24 ~= 1.6 Hz toggle: visibly blinking without extra logic.
    reg [23:0] cnt = 24'd0;

    always @(posedge clk)
        cnt <= cnt + 24'd1;

    assign led = cnt[23];

endmodule
