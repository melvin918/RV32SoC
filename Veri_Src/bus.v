`include "defines.v"

module bus #(
    parameter NrDevices = 1,
    parameter NrHosts = 1,
    parameter DataWidth = 32,
    parameter AddressWidth = 32
)(

    input logic clk_i,
    input logic rst_i,

    input logic host_req_i [NrHosts],
    input logic [AddressWidth-1:0] host_addr_i [NrHosts],
    input logic host_we_i [NrHosts],
    input logic [DataWidth/8-1:0] host_be_i [NrHosts],
    input logic [DataWidth-1:0] host_wdata_i [NrHosts],

    output logic host_gnt_o [NrHosts],
    output logic host_rvalid_o [NrHosts],
    output logic [DataWidth-1:0] host_rdata_o [NrHosts],
    output logic host_err_o [NrHosts],

    input logic device_rvalid_i [NrDevices],
    input logic [DataWidth-1:0] device_rdata_i [NrDevices],
    input logic device_err_i [NrDevices],

    output logic device_req_o [NrDevices],
    output logic [AddressWidth-1:0] device_addr_o [NrDevices],
    output logic device_we_o [NrDevices],
    output logic [DataWidth/8-1:0] device_be_o [NrDevices],
    output logic [DataWidth-1:0] device_wdata_o [NrDevices],

    input logic [AddressWidth-1:0] cfg_device_addr_base [NrDevices],
    input logic [AddressWidth-1:0] cfg_device_addr_mask [NrDevices]

);

    localparam NumBitsHostSel = (NrHosts > 1) ? $clog2(NrHosts) : 1;
    localparam NumBitsDeviceSel = (NrDevices > 1) ? $clog2(NrDevices) : 1;

    logic [NumBitsHostSel-1:0] host_sel_req;
    logic [NumBitsDeviceSel-1:0] device_sel_req;

    //  logic [NumBitsHostSel-1:0] host_sel_resp;
    //  logic [NumBitsDeviceSel-1:0] device_sel_resp;

    // one host : nothing to arbitrate (and no req -> addr -> err -> req loop)
    generate
        if (NrHosts == 1) begin : gen_one_host
            assign host_sel_req = '0;
        end
        else begin : gen_arbiter
            always_comb begin
                host_sel_req ='0;
                for (int i = NrHosts -1; i >= 0; i--) begin
                    if (host_req_i[i]) begin
                        host_sel_req = NumBitsHostSel'(i);
                    end
                end
            end
        end
    endgenerate

    logic [AddressWidth-1:0] sel_addr;
    logic addr_hit;                              // 0 = no device at sel_addr
    assign sel_addr = host_addr_i[host_sel_req];

    always_comb begin
        device_sel_req = '0;
        addr_hit = 1'b0;
        for(int j = 0; j < NrDevices; j++) begin
            if ((sel_addr & cfg_device_addr_mask[j]) == cfg_device_addr_base[j]) begin
                device_sel_req = NumBitsDeviceSel '(j);
                addr_hit = 1'b1;
            end
        end
    end
    
    /*
    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            host_sel_resp <= '0;
            device_sel_resp <= '0;
        end
        else if (host_req_i[host_sel_req]) begin
            host_sel_resp <= host_sel_req;
            device_sel_resp <= device_sel_req;
        end
    end
    */

    always_comb  begin
        for (int i = 0; i < NrDevices; i++) begin
            device_req_o[i] = '0;
            device_addr_o[i] = '0;
            device_we_o[i] = '0;
            device_be_o[i] = '0;
            device_wdata_o[i] = '0;
        
            if (NumBitsDeviceSel'(i) == device_sel_req) begin
                device_req_o[i] = host_req_i[host_sel_req] && addr_hit;
                device_addr_o[i] = sel_addr;
                device_we_o[i] = host_we_i[host_sel_req];
                device_be_o[i] = host_be_i[host_sel_req];
                device_wdata_o[i] = host_wdata_i[host_sel_req];
            end
        end

        for (int j = 0; j < NrHosts; j++) begin
            host_gnt_o[j] = '0;
            if (NumBitsHostSel'(j) == host_sel_req) begin
                host_gnt_o[j] = host_req_i[j];
            end
        end
    end 

    always_comb begin
        for (int j = 0; j < NrHosts; j++) begin
            host_rvalid_o[j] = '0;
            host_rdata_o[j] = '0;
            host_err_o[j] = '0;
            
            if (NumBitsHostSel'(j) == host_sel_req) begin
                host_rvalid_o[j] = device_rvalid_i[device_sel_req];
                host_rdata_o[j] = device_rdata_i[device_sel_req];
                host_err_o[j] = device_err_i[device_sel_req] || !addr_hit;
            end
        end
    end


endmodule
