// UART Design

module baud_rate_generator (
    input  clk,
    input  rst,
    output tx_clk_en,
    output rx_clk_en
);

    reg [12:0] tx_counter;
    reg [9:0]  rx_counter;

    always @(posedge clk) begin
        if (rst)
            tx_counter <= 0;
        else if (tx_counter == 5208)
            tx_counter <= 0;
        else
            tx_counter <= tx_counter + 1'b1;
    end

    always @(posedge clk) begin
        if (rst)
            rx_counter <= 0;
        else if (rx_counter == 325)
            rx_counter <= 0;
        else
            rx_counter <= rx_counter + 1'b1;
    end

    assign tx_clk_en = (tx_counter == 0) ? 1'b1 : 1'b0;
    assign rx_clk_en = (rx_counter == 0) ? 1'b1 : 1'b0;

endmodule


module transmitter (
    input        clk,
    input        wr_en,
    input        cnt,
    input        rst,
    input  [7:0] data_in,
    output reg   tx,
    output       busy
);

    parameter idle_state  = 2'b00;
    parameter start_state = 2'b01;
    parameter data_state  = 2'b10;
    parameter stop_state  = 2'b11;

    reg [7:0] data;
    reg [2:0] index;
    reg [1:0] state = idle_state;

    always @(posedge clk) begin
        if (rst) begin
            state <= idle_state;
            tx    <= 1'b1;
            index <= 0;
            data  <= 0;
        end
        else begin
            case (state)
                idle_state: begin
                    tx <= 1'b1;
                    if (wr_en) begin
                        state <= start_state;
                        data  <= data_in;
                        index <= 0;
                    end
                    else
                        state <= idle_state;
                end

                start_state: begin
                    if (cnt) begin
                        tx    <= 1'b0;
                        state <= data_state;
                    end
                end

                data_state: begin
                    if (cnt) begin
                        tx <= data[index];
                        if (index == 7)
                            state <= stop_state;
                        else
                            index <= index + 1'b1;
                    end
                end

                stop_state: begin
                    if (cnt) begin
                        tx    <= 1'b1;
                        state <= idle_state;
                    end
                end

                default: begin
                    tx    <= 1'b1;
                    state <= idle_state;
                end
            endcase
        end
    end

    assign busy = (state != idle_state);

endmodule


module uart_receiver (
    input        clk,
    input        rst,
    input        rx,
    input        rdy_clr,
    input        clk_en,
    output reg   rdy,
    output reg [7:0] data_out
);

    parameter start_state    = 2'b00;
    parameter data_out_state = 2'b01;
    parameter step_state     = 2'b10;

    reg [1:0] state = start_state;
    reg [3:0] sample = 0;
    reg [3:0] index = 0;
    reg [7:0] temp_register = 8'b0;

    always @(posedge clk) begin
        if (rst) begin
            rdy            <= 0;
            data_out       <= 0;
            state          <= start_state;
            sample         <= 0;
            index           <= 0;
            temp_register  <= 0;
        end
        else begin
            if (rdy_clr)
                rdy <= 0;

            if (clk_en) begin
                case (state)
                    start_state: begin
                        if (rx == 0 && sample != 15)
                            sample <= sample + 1'b1;

                        if (sample == 15) begin
                            state         <= data_out_state;
                            sample        <= 0;
                            index         <= 0;
                            temp_register <= 0;
                        end
                    end

                    data_out_state: begin
                        sample <= sample + 1'b1;

                        if (sample == 8) begin
                            temp_register[index] <= rx;
                            index <= index + 1'b1;
                        end

                        if (index == 8 && sample == 15)
                            state <= step_state;
                    end

                    step_state: begin
                        if (sample == 15) begin
                            state    <= start_state;
                            data_out <= temp_register;
                            rdy      <= 1'b1;
                            sample   <= 0;
                        end
                        else
                            sample <= sample + 1'b1;
                    end

                    default: begin
                        state <= start_state;
                    end
                endcase
            end
        end
    end

endmodule


module uart_top (
    input        clk,
    input        rst,
    input        wr_en,
    input        rdy_clr,
    input  [7:0] data_in,
    output       busy,
    output       rdy,
    output [7:0] data_out
);

    wire rx_clk_en;
    wire tx_clk_en;
    wire tx_temp;

    baud_rate_generator bg (
        .clk       (clk),
        .rst       (rst),
        .tx_clk_en (tx_clk_en),
        .rx_clk_en (rx_clk_en)
    );

    transmitter us (
        .clk     (clk),
        .wr_en   (wr_en),
        .cnt     (tx_clk_en),
        .rst     (rst),
        .data_in (data_in),
        .tx      (tx_temp),
        .busy    (busy)
    );

    uart_receiver ur (
        .clk      (clk),
        .rx       (tx_temp),
        .rst      (rst),
        .rdy_clr  (rdy_clr),
        .clk_en   (rx_clk_en),
        .rdy      (rdy),
        .data_out (data_out)
    );

endmodule
