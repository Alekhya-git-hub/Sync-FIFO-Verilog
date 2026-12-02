`timescale 1ns/1ps
module sync_fifo #(
    parameter DATA_WIDTH = 16,
    parameter DEPTH = 32,
    parameter ALMOST_FULL_LEVEL = DEPTH - 2,  // almost_full when count >= this
    parameter ALMOST_EMPTY_LEVEL = 2           // almost_empty when count <= this
)(
    input clk,
    input rst,
    input wr_en,
    input rd_en,
    input [DATA_WIDTH-1:0] data_in,
    output reg [DATA_WIDTH-1:0] data_out,
    output full,
    output empty,
    output almost_full,
    output almost_empty
);

    localparam ADDR_W = $clog2(DEPTH);

    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    reg [ADDR_W-1:0]     wr_ptr, rd_ptr;
    reg [ADDR_W:0]  count;               // 0 .. DEPTH

    assign full         = (count == DEPTH);
    assign empty        = (count == 0);
    assign almost_full  = (count >= ALMOST_FULL_LEVEL);
    assign almost_empty = (count <= ALMOST_EMPTY_LEVEL);

    // Writes/reads are accepted only when legal (no overflow / underflow)
    wire do_wr = wr_en && !full;
    wire do_rd = rd_en && !empty;

    // Memory write (no reset needed)
    always @(posedge clk) begin
        if (do_wr)
            mem[wr_ptr] <= data_in;
    end

    
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            wr_ptr   <= 0;
            rd_ptr   <= 0;
            count    <= 0;
            data_out <= {DATA_WIDTH{1'b0}};
        end else begin
            if (do_wr)
                wr_ptr <= (wr_ptr == DEPTH-1) ? 0 : wr_ptr + 1'b1;

            if (do_rd) begin
                data_out <= mem[rd_ptr];
                rd_ptr   <= (rd_ptr == DEPTH-1) ? 0 : rd_ptr + 1'b1;
            end

            case ({do_wr, do_rd})
                2'b10:   count <= count + 1'b1;
                2'b01:   count <= count - 1'b1;
                default: count <= count;   // idle or simultaneous r/w
            endcase
        end
    end

endmodule
