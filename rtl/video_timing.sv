`timescale 1ns / 1ps
// Adapted from the supplied ECE 385 VGA controller (Kloepper/Kempf/Meng/Cheng).
// Same 800x525 / 640x480 timing and named ports. Synchronous counter reset avoids
// asynchronous address changes on waveform BRAM. Syncs describe the current x/y.
module voicelab_vga_controller (
    input logic pixel_clk, reset,
    output logic hs, vs, active_nblank, sync,
    output logic [9:0] drawX, drawY
);
    always_ff @(posedge pixel_clk)
    begin
        if (reset) begin drawX <= 0; drawY <= 0; end
        else if (drawX == 799)
        begin
            drawX <= 0;
            if (drawY == 524) drawY <= 0;
            else drawY <= drawY + 1'b1;
        end
        else drawX <= drawX + 1'b1;
    end
    assign hs = !(drawX >= 656 && drawX < 752);
    assign vs = !(drawY >= 490 && drawY < 492);
    assign active_nblank = drawX < 640 && drawY < 480;
    assign sync = 1'b0;
endmodule
