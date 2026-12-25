`timescale 1ns / 1ps
// Separate sensor-only project. Disconnect motors/buzzer before programming.
module ir_sensor_diagnostic #(
    parameter SENSOR_ACTIVE_LOW=1
)(
    input wire CLOCK_50,
    input wire [3:0] KEY,
    output wire [9:0] LEDR,
    inout wire [35:0] GPIO_0
);
    wire rst_n=KEY[0];
    reg [15:0] sample_count;
    reg [2:0] sensor_meta,sensor_sync,sensor_filtered;
    reg [2:0] stable_count [0:2];
    integer i;
    wire [2:0] occupied=SENSOR_ACTIVE_LOW ? ~sensor_sync : sensor_sync;
    assign GPIO_0=36'bz;
    assign LEDR[2:0]=sensor_filtered; // S1/S2/S3 accepted detection
    assign LEDR[5:3]=occupied;        // S1/S2/S3 synchronized unfiltered detection
    assign LEDR[8:6]=sensor_sync;     // S1/S2/S3 raw electrical logic
    assign LEDR[9]=rst_n;
    always @(posedge CLOCK_50 or negedge rst_n) begin
        if(!rst_n) begin
            sample_count<=0;
            sensor_meta<=SENSOR_ACTIVE_LOW ? 3'b111:3'b000;
            sensor_sync<=SENSOR_ACTIVE_LOW ? 3'b111:3'b000;
            sensor_filtered<=0;
            for(i=0;i<3;i=i+1) stable_count[i]<=0;
        end else begin
            sensor_meta<=GPIO_0[15:13]; sensor_sync<=sensor_meta;
            if(sample_count==49999) begin
                sample_count<=0;
                for(i=0;i<3;i=i+1) begin
                    if(occupied[i]==sensor_filtered[i]) stable_count[i]<=0;
                    else if(stable_count[i]==4) begin
                        stable_count[i]<=0; sensor_filtered[i]<=occupied[i];
                    end else stable_count[i]<=stable_count[i]+1'b1;
                end
            end else sample_count<=sample_count+1'b1;
        end
    end
endmodule
