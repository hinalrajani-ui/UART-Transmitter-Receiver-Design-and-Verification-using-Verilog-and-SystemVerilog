// UART SystemVerilog Testbench

interface uart_if(input logic clk);

    logic rst;
    logic wr_en;
    logic rdy_clr;

    logic [7:0] data_in;
    logic [7:0] data_out;

    logic busy;
    logic rdy;

    clocking drv_cb @(posedge clk);
        default input #1step output #0;
        output rst;
        output wr_en;
        output rdy_clr;
        output data_in;
        input busy;
        input rdy;
    endclocking

    clocking mon_cb @(posedge clk);
        default input #1step;
        input rdy;
        input data_out;
    endclocking

    modport DRIVER(clocking drv_cb, input clk);
    modport MONITOR(clocking mon_cb, input rdy, input data_out, input clk);

endinterface


class uart_txn;

    rand bit [7:0] data;
         bit [7:0] data_out;

    function void display(string msg);
        $display("%s | DATA = %0h | DATA_OUT = %0h",
                 msg, data, data_out);
    endfunction

endclass


class uart_generator;

    uart_txn txn;
    mailbox #(uart_txn) gen2drv;
    int num_txns;

    function new(mailbox #(uart_txn) gen2drv, int num_txns = 10);
        this.gen2drv = gen2drv;
        this.num_txns = num_txns;
    endfunction

    task run();
        repeat (num_txns) begin
            txn = new();
            if (!txn.randomize())
                $fatal(1, "Transaction randomization failed");
            txn.display("GENERATOR GENERATED");
            gen2drv.put(txn);
        end
    endtask

endclass


class driver;

    uart_txn txn;
    virtual uart_if.DRIVER vif;
    mailbox #(uart_txn) gen2drv;
    mailbox #(uart_txn) drv2rm;

    function new(
        virtual uart_if.DRIVER vif,
        mailbox #(uart_txn) gen2drv,
        mailbox #(uart_txn) drv2rm
    );
        this.vif = vif;
        this.gen2drv = gen2drv;
        this.drv2rm = drv2rm;
    endfunction

    task reset_phase();
        vif.drv_cb.rst <= 1'b1;
        vif.drv_cb.wr_en <= 1'b0;
        vif.drv_cb.rdy_clr <= 1'b0;
        repeat (5) @(vif.drv_cb);
        vif.drv_cb.rst <= 1'b0;
    endtask

    task run();
        reset_phase();
        forever begin
            gen2drv.get(txn);
            send();
        end
    endtask

    task send();
        @(vif.drv_cb);
        vif.drv_cb.data_in <= txn.data;
        vif.drv_cb.wr_en <= 1'b1;

        @(vif.drv_cb);
        vif.drv_cb.wr_en <= 1'b0;

        while (vif.drv_cb.busy !== 1'b1) @(vif.drv_cb);
        while (vif.drv_cb.busy !== 1'b0) @(vif.drv_cb);
        while (vif.drv_cb.rdy !== 1'b1) @(vif.drv_cb);

        txn.display("DRIVER : DATA SENT");
        drv2rm.put(txn);

        @(vif.drv_cb);
        vif.drv_cb.rdy_clr <= 1'b1;

        @(vif.drv_cb);
        vif.drv_cb.rdy_clr <= 1'b0;
    endtask

endclass


class uart_monitor;

    virtual uart_if.MONITOR vif;
    mailbox #(uart_txn) mon2sb;
    uart_txn txn;

    function new(
        virtual uart_if.MONITOR vif,
        mailbox #(uart_txn) mon2sb
    );
        this.vif = vif;
        this.mon2sb = mon2sb;
    endfunction

    task run();
        forever begin
            @(posedge vif.rdy);
            @(vif.mon_cb);

            txn = new();
            txn.data_out = vif.mon_cb.data_out;
            txn.data     = vif.mon_cb.data_out;

            txn.display("MONITOR CAPTURED THE DATA");
            mon2sb.put(txn);
        end
    endtask

endclass


class uart_ref_model;

    uart_txn txn, exp;
    mailbox #(uart_txn) drv2rm;
    mailbox #(uart_txn) rm2sb;

    function new(
        mailbox #(uart_txn) drv2rm,
        mailbox #(uart_txn) rm2sb
    );
        this.drv2rm = drv2rm;
        this.rm2sb = rm2sb;
    endfunction

    task run();
        forever begin
            drv2rm.get(txn);
            exp = new();
            exp.data     = txn.data;
            exp.data_out = txn.data;

            rm2sb.put(exp);
            exp.display("RM GENERATED");
        end
    endtask

endclass


class uart_sb;

    mailbox #(uart_txn) rm2sb;
    mailbox #(uart_txn) mon2sb;

    bit [7:0] act_data, exp_data;
    uart_txn act, exp;
    int num_txns = 0;

    covergroup cov;
        coverpoint exp_data {
            bins low_vals  = {[0:63]};
            bins mid_vals  = {[64:127]};
            bins high_vals = {[128:255]};
        }
    endgroup

    function new(
        mailbox #(uart_txn) rm2sb,
        mailbox #(uart_txn) mon2sb
    );
        this.rm2sb = rm2sb;
        this.mon2sb = mon2sb;
        cov = new();
    endfunction

    task run();
        forever begin
            fork
                mon2sb.get(act);
                rm2sb.get(exp);
            join

            act_data = act.data_out;
            exp_data = exp.data;

            if (act_data == exp_data)
                $display("COMPARISON SUCCESS | ACTUAL=%0h EXPECTED=%0h",
                         act_data, exp_data);
            else
                $display("COMPARISON FAILED | ACTUAL=%0h EXPECTED=%0h",
                         act_data, exp_data);

            cov.sample();
            num_txns++;
        end
    endtask

    function void report();
        $display("TOTAL TRANSACTIONS = %0d", num_txns);
        $display("COVERAGE = %0f", cov.get_coverage());
    endfunction

endclass


module tb_top;

    bit clk = 0;
    always #5 clk = ~clk;

    uart_if intf(clk);

    uart_top dut (
        .clk      (clk),
        .rst      (intf.rst),
        .wr_en    (intf.wr_en),
        .rdy_clr  (intf.rdy_clr),
        .data_in  (intf.data_in),
        .busy     (intf.busy),
        .rdy      (intf.rdy),
        .data_out (intf.data_out)
    );

    mailbox #(uart_txn) gen2drv;
    mailbox #(uart_txn) drv2rm;
    mailbox #(uart_txn) rm2sb;
    mailbox #(uart_txn) mon2sb;

    uart_generator gen;
    driver drv;
    uart_monitor mon;
    uart_ref_model rm;
    uart_sb sb;

    initial begin
        gen2drv = new();
        drv2rm = new();
        rm2sb = new();
        mon2sb = new();

        gen = new(gen2drv, 10);
        drv = new(intf, gen2drv, drv2rm);
        mon = new(intf, mon2sb);
        rm = new(drv2rm, rm2sb);
        sb = new(rm2sb, mon2sb);

        fork
            gen.run();
            drv.run();
            mon.run();
            rm.run();
            sb.run();
        join_none

        wait(sb.num_txns == 10);
        sb.report();

        #20;
        $finish;
    end

endmodule
