// EVN bring-up: blink the on-board RGB LED using the chip's internal 48 MHz oscillator.
module blink (output led_r, output led_g, output led_b);
    wire clk;
    SB_HFOSC #(.CLKHF_DIV("0b10")) osc (.CLKHFEN(1'b1), .CLKHFPU(1'b1), .CLKHF(clk)); // 12 MHz
    reg [23:0] cnt = 0;
    always @(posedge clk) cnt <= cnt + 1;
    SB_RGBA_DRV #(.CURRENT_MODE("0b1"), .RGB0_CURRENT("0b000001"),
                  .RGB1_CURRENT("0b000001"), .RGB2_CURRENT("0b000001")) rgb (
        .CURREN(1'b1), .RGBLEDEN(1'b1),
        .RGB0PWM(1'b0), .RGB1PWM(1'b0), .RGB2PWM(cnt[23]),   // RGB2 = red, ~0.7 s blink
        .RGB0(led_g), .RGB1(led_b), .RGB2(led_r));
endmodule
