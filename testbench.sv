module tb_sync_fifo;

    parameter DATA_WIDTH         = 16;
    parameter DEPTH              = 32;
    parameter ALMOST_FULL_LEVEL  = DEPTH - 2;
    parameter ALMOST_EMPTY_LEVEL = 2;

    reg clk = 0;
    reg rst;
    reg wr_en, rd_en;
    reg  [DATA_WIDTH-1:0] data_in;
    wire [DATA_WIDTH-1:0] data_out;
    wire full, empty, almost_full, almost_empty;

    sync_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .ALMOST_FULL_LEVEL(ALMOST_FULL_LEVEL),
        .ALMOST_EMPTY_LEVEL(ALMOST_EMPTY_LEVEL)
    ) dut (
        .clk(clk), .rst(rst),
        .wr_en(wr_en), .rd_en(rd_en),
        .data_in(data_in), .data_out(data_out),
        .full(full), .empty(empty),
        .almost_full(almost_full), .almost_empty(almost_empty)
    );

    // 100 MHz clock
    always #5 clk = ~clk;

    // Reference model 
    reg [DATA_WIDTH-1:0] ref_mem [0:DEPTH-1];
    integer m_wr, m_rd, m_count;
    reg m_do_wr, m_do_rd;
    reg check_pending;
    reg [DATA_WIDTH-1:0] exp_data;

    integer errors = 0;
    integer writes_done = 0;
    integer reads_done  = 0;

    always @(posedge clk) begin
        if (rst) begin
            m_wr = 0; m_rd = 0; m_count = 0;
            check_pending = 0;
        end else begin
            m_do_wr = wr_en && (m_count < DEPTH);
            m_do_rd = rd_en && (m_count > 0);

            check_pending = 0;
            if (m_do_rd) begin
                exp_data      = ref_mem[m_rd];
                check_pending = 1;
                m_rd          = (m_rd + 1) % DEPTH;
                reads_done    = reads_done + 1;
            end
            if (m_do_wr) begin
                ref_mem[m_wr] = data_in;
                m_wr          = (m_wr + 1) % DEPTH;
                writes_done   = writes_done + 1;
            end
            m_count = m_count + (m_do_wr ? 1 : 0) - (m_do_rd ? 1 : 0);
        end
    end

    //  Checker (runs on negedge) 
    always @(negedge clk) begin
        if (!rst) begin
            if (check_pending && (data_out !== exp_data)) begin
                errors = errors + 1;
                $display("[%0t] ERROR data: got %h expected %h", $time, data_out, exp_data);
            end
            if (full !== (m_count == DEPTH)) begin
                errors = errors + 1;
                $display("[%0t] ERROR full: got %b, model count=%0d", $time, full, m_count);
            end
            if (empty !== (m_count == 0)) begin
                errors = errors + 1;
                $display("[%0t] ERROR empty: got %b, model count=%0d", $time, empty, m_count);
            end
            if (almost_full !== (m_count >= ALMOST_FULL_LEVEL)) begin
                errors = errors + 1;
                $display("[%0t] ERROR almost_full: got %b, model count=%0d", $time, almost_full, m_count);
            end
            if (almost_empty !== (m_count <= ALMOST_EMPTY_LEVEL)) begin
                errors = errors + 1;
                $display("[%0t] ERROR almost_empty: got %b, model count=%0d", $time, almost_empty, m_count);
            end
        end
    end
    // Drives inputs one cycle (applied at negedge, sampled at next posedge)
    task cycle(input w, input r, input [DATA_WIDTH-1:0] d);
        begin
            @(negedge clk);
            wr_en   = w;
            rd_en   = r;
            data_in = d;
        end
    endtask

    task do_reset;
        begin
            @(negedge clk);
            rst = 1; wr_en = 0; rd_en = 0; data_in = 0;
            repeat (2) @(negedge clk);
            rst = 0;
        end
    endtask

    integer i;

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(1, tb_sync_fifo);   // only top-level testbench signals
        $dumpvars(1, dut); 

        rst = 0; wr_en = 0; rd_en = 0; data_in = 0;
        m_wr = 0; m_rd = 0; m_count = 0; check_pending = 0;

        //  Test 1: reset 
        $display("TEST 1: reset");
        do_reset;
        @(negedge clk);
        if (!empty || full) begin
            errors = errors + 1;
            $display("ERROR: flags wrong after reset");
        end

        // Test 2: fill to full with back-to-back writes 
        $display("TEST 2: fill to full (back-to-back writes)");
        for (i = 0; i < DEPTH; i = i + 1)
            cycle(1, 0, $random);
        cycle(0, 0, 0);
        @(negedge clk);
        if (!full) begin
            errors = errors + 1;
            $display("ERROR: FIFO should be full");
        end

        //  Test 3: overflow attempts (writes while full must be ignored)
        $display("TEST 3: overflow attempts");
        for (i = 0; i < 4; i = i + 1)
            cycle(1, 0, 16'hDEAD);
        cycle(0, 0, 0);

        // Test 4: drain to empty with back-to-back reads
        $display("TEST 4: drain to empty (back-to-back reads)");
        for (i = 0; i < DEPTH; i = i + 1)
            cycle(0, 1, 0);
        cycle(0, 0, 0);
        @(negedge clk);
        if (!empty) begin
            errors = errors + 1;
            $display("ERROR: FIFO should be empty");
        end

        // Test 5: underflow attempts (reads while empty must be ignored) 
        $display("TEST 5: underflow attempts");
        for (i = 0; i < 4; i = i + 1)
            cycle(0, 1, 0);
        cycle(0, 0, 0);

        // Test 6: simultaneous read and write 
        $display("TEST 6: simultaneous read/write");
        for (i = 0; i < 5; i = i + 1)           // preload a few entries
            cycle(1, 0, $random);
        for (i = 0; i < 40; i = i + 1)          // count should stay constant
            cycle(1, 1, $random);
        cycle(0, 0, 0);

        // Test 7: simultaneous r/w when full and when empty 
        $display("TEST 7: simultaneous r/w at full and at empty boundaries");
        do_reset;
        cycle(1, 1, 16'hAAAA);                  // empty: only the write is legal
        for (i = 0; i < DEPTH; i = i + 1)       // fill
            cycle(1, 0, $random);
        cycle(1, 1, 16'h5555);                  // full: only the read is legal
        cycle(0, 0, 0);

        // Test 8: pointer wrap-around (many more transfers than DEPTH)
        $display("TEST 8: pointer wrap-around");
        do_reset;
      for (i = 0; i < DEPTH*5 ; i = i + 1) begin
            cycle(1, 0, $random);
            cycle(0, 1, 0);
        end
        cycle(0, 0, 0);

        // Test 9: random stress
        $display("TEST 9: random stress");
      for (i = 0; i < 3000; i = i + 1)
            cycle($random, $random, $random);
        cycle(0, 0, 0);

        //  Test 10: reset in the middle of operation 
        $display("TEST 10: reset mid-operation");
        for (i = 0; i < 10; i = i + 1)
            cycle(1, 0, $random);
        do_reset;
        @(negedge clk);
        if (!empty) begin
            errors = errors + 1;
            $display("ERROR: FIFO should be empty after mid-operation reset");
        end

        repeat (3) @(negedge clk);

        $display("-----------------------------------------");
        $display("Writes accepted: %0d, Reads accepted: %0d", writes_done, reads_done);
        if (errors == 0)
            $display("RESULT: PASS (0 errors)");
        else
            $display("RESULT: FAIL (%0d errors)", errors);
        $display("-----------------------------------------");
        $finish;
    end

    // Safety timeout
    initial begin
        #5_000_000;
        $display("TIMEOUT");
        $finish;
    end

endmodule
