// Stage 1 of the camera -> FPGA -> actuator loop: drive the GT-023R pads one at
// a time so pad polarity, wheel motion and motor type can be measured by eye.
// No camera yet, and no test equipment assumed.
//
// The chassis photos show two motors: one driving the rear axle, and one behind
// the front wheels' steering linkage. So the GT-023R's two H-bridge channels are
// most likely F/B = drive, L/R = steering, where the steering motor runs into a
// mechanical end stop. Steering is therefore pulsed briefly (STEER_MS) instead of
// being held on, and every phase is duty limited (DUTY_PERMILLE, 100 Hz) so a
// wrong guess only nudges the car.
//
// Sequence, 10 phases then repeat:
//   idle -> F -> idle -> B -> idle -> L -> idle -> R -> idle -> aux(pin 13)
//
// Bench notes:
//   - Idle = all pads low, which matches the receiver IC's idle state, so the
//     FPGA does not fight the (now useless) receiver until a pad is driven.
//   - Pad polarity is unmeasured (memo §2). If the car drives when a pad should
//     be idle, rebuild with ACTIVE_LOW=1; no rewiring needed.
//   - `aux` is pin 13, the only pin with no board function: bank 3 runs at
//     VCCIO 1.8 V, so this phase answers whether a 1.8 V high is enough for the
//     GT-023R inputs - which decides whether the DVP camera (41-44/46) and four
//     pad outputs can coexist.
//   - Set DUTY_PERMILLE=1000 once direction and polarity are confirmed.
module rc_drive #(
    parameter integer CLK_HZ        = 27_000_000,
    parameter integer IDLE_MS       = 1000,
    parameter integer DRIVE_MS      = 1500,   // F / B (rear axle motor)
    parameter integer STEER_MS      = 300,    // L / R (steering motor, end stops)
    parameter integer PWM_HZ        = 100,
    parameter integer DUTY_PERMILLE = 250,    // 0..1000, 250 = 25 %
    parameter         ACTIVE_LOW    = 0
) (
    input  clk,      // 27 MHz, pin 45
    output led,      // heartbeat, pin 10 (dual-purpose MODE/DONE pin)
    output f,        // forward pad
    output b,        // backward pad
    output l,        // left pad
    output r,        // right pad
    output aux       // pin 13 (bank 3 = 1.8 V): pad-drive feasibility probe
);

    localparam integer T_IDLE = (CLK_HZ / 1000) * IDLE_MS;
    localparam integer T_DRV  = (CLK_HZ / 1000) * DRIVE_MS;
    localparam integer T_STE  = (CLK_HZ / 1000) * STEER_MS;
    localparam integer PWM_PER = CLK_HZ / PWM_HZ;
    localparam integer PWM_ON  = (PWM_PER * DUTY_PERMILLE) / 1000;

    reg [31:0] step_cnt = 32'd0;
    reg [31:0] pwm_cnt  = 32'd0;
    reg [3:0]  phase    = 4'd0;

    wire pwm_on = (pwm_cnt < PWM_ON);

    reg [31:0] phase_len;

    always @(*) begin
        case (phase)
            4'd1, 4'd3: phase_len = T_DRV;   // F, B
            4'd5, 4'd7,
            4'd9:       phase_len = T_STE;   // L, R, aux
            default:    phase_len = T_IDLE;
        endcase
    end

    always @(posedge clk) begin
        pwm_cnt <= (pwm_cnt == PWM_PER - 1) ? 32'd0 : pwm_cnt + 32'd1;

        if (step_cnt >= phase_len - 1) begin
            step_cnt <= 32'd0;
            phase    <= (phase == 4'd9) ? 4'd0 : phase + 4'd1;
        end else begin
            step_cnt <= step_cnt + 32'd1;
        end
    end

    wire drive_f = (phase == 4'd1) & pwm_on;
    wire drive_b = (phase == 4'd3) & pwm_on;
    wire drive_l = (phase == 4'd5) & pwm_on;
    wire drive_r = (phase == 4'd7) & pwm_on;
    wire drive_a = (phase == 4'd9) & pwm_on;

    assign f = ACTIVE_LOW ? ~drive_f : drive_f;
    assign b = ACTIVE_LOW ? ~drive_b : drive_b;
    assign l = ACTIVE_LOW ? ~drive_l : drive_l;
    assign r = ACTIVE_LOW ? ~drive_r : drive_r;
    assign aux = drive_a;

    // Heartbeat: proves the design is running and the clock is alive.
    reg [24:0] hb = 25'd0;

    always @(posedge clk)
        hb <= hb + 25'd1;

    assign led = hb[24];

endmodule
