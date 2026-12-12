// Simulation stand-ins for iCE40-only primitives
module SB_HFOSC #(parameter CLKHF_DIV = "0b00") (input CLKHFEN, input CLKHFPU, output reg CLKHF = 0);
    always #41.667 CLKHF = ~CLKHF;   // 12 MHz
endmodule
module SB_RGBA_DRV #(parameter CURRENT_MODE = "", RGB0_CURRENT = "", RGB1_CURRENT = "", RGB2_CURRENT = "")
    (input CURREN, input RGBLEDEN, input RGB0PWM, input RGB1PWM, input RGB2PWM,
     output RGB0, output RGB1, output RGB2);
    assign RGB0 = RGB0PWM; assign RGB1 = RGB1PWM; assign RGB2 = RGB2PWM;
endmodule
