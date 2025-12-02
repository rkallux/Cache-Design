//=========================================================================
// Base Blocking Cache Datapath
//=========================================================================

`ifndef LAB3_MEM_CACHE_BASE_DPATH_V
`define LAB3_MEM_CACHE_BASE_DPATH_V

`include "vc/regfiles.v"
`include "vc/regs.v"
`include "vc/muxes.v"
`include "vc/mem-msgs.v"

module Tag_Array
#(
  parameter tag_length = 24
)
(
  input clk,
  input reset,

  input logic read_en,
  input logic [2:0] read_addr,

  input logic write_en,
  input logic [2:0] write_addr,
  input logic [tag_length-1:0] write_data,

  output [tag_length-1:0] read_data
);

logic [tag_length-1:0] regFile_read_out;

assign read_data = read_en ? regFile_read_out : '0;

  vc_Regfile_1r1w #(
    .p_data_nbits(tag_length),
    .p_num_entries(8)
  ) array (
    .clk(clk),
    .reset(reset),
    .read_addr(read_addr),
    .read_data(regFile_read_out),
    .write_en(write_en),
    .write_data(write_data),
    .write_addr(write_addr)
  );

endmodule


module Data_Array
(
  input clk,
  input reset,
  input logic read_en,
  input logic [2:0] read_addr,

  input logic [3:0] write_word_en,
  input logic write_en,
  input logic way_sel,
  input logic [2:0] write_addr,
  input logic [127:0] write_data,

  output [127:0] read_data
);
  logic [3:0] final_read_addr;
  logic [3:0] final_write_addr;

  assign final_read_addr = {way_sel, read_addr};
  assign final_write_addr = {way_sel, write_addr};

  logic [127:0] write_input;

  always_comb begin
    case(write_word_en)
      4'b0001: begin  write_input = {rfile[final_write_addr][127:32], write_data [31:0]}; end 
      4'b0010: begin  write_input = {rfile[final_write_addr][127:64], write_data [63:32], rfile[final_write_addr][31:0]}; end 
      4'b0100: begin  write_input = {rfile[final_write_addr][127:96], write_data [95:64], rfile[final_write_addr][63:0]}; end 
      4'b1000: begin  write_input = {write_data [127:96], rfile[final_write_addr][95:0]}; end 
      default : begin  write_input = write_data;  end
    endcase
  end
 
  logic [127:0] regFile_read_out;

  assign read_data = read_en ? regFile_read_out : 128'b0;

  logic [127:0] rfile [15:0];

  assign regFile_read_out = rfile[final_read_addr];

  always_ff @( posedge clk ) begin
    if ( write_en ) 
      rfile[final_write_addr] <= write_input;
  end

endmodule

// Write word enable decoder; sets the word enable signal from the address's
// word offset
module Wwen_Dec 
(
  input logic [1:0] word_offset,
  output logic [3:0] word_enable
);

always_comb begin
word_enable = 4'h0;
if (word_offset == 2'd0) 
  word_enable = 4'b0001;
else if (word_offset == 2'd1) 
  word_enable = 4'b0010;
else if (word_offset == 2'd2) 
  word_enable = 4'b0100;
else if (word_offset == 2'd3) 
  word_enable = 4'b1000;
end
endmodule
 

module lab3_mem_CacheAltDpath
#(
  parameter p_num_banks = 1
)
(
  input  logic          clk,
  input  logic          reset,

  // Processor <-> Cache Interface

  input  mem_req_4B_t   proc2cache_reqstream_msg,
  output mem_resp_4B_t  proc2cache_respstream_msg,

  // Cache <-> Memory Interface

  output mem_req_16B_t  cache2mem_reqstream_msg,
  input  mem_resp_16B_t cache2mem_respstream_msg,

  input logic ctrl2dpath_cachereq_en,
  input logic ctrl2dpath_memresp_en,
  input logic ctrl2dpath_write_data_mux_sel,
  input logic ctrl2dpath_ww_mux_sel,


  input logic ctrl2dpath_tag_array_ren,
  input logic ctrl2dpath_tag_array_wen,

  input logic ctrl2dpath_data_array_ren,
  input logic ctrl2dpath_data_array_wen,

  input logic ctrl2dpath_evict_addr_reg_en,
 
  input logic [1:0] ctrl2dpath_memreq_addr_mux_sel,

  input logic [3:0] ctrl2dpath_memreq_type,
  input logic ctrl2dpath_read_data_zero_mux_sel,
  input logic ctrl2dpath_read_data_reg_en,
  input logic [3:0] ctrl2dpath_cacheresp_type,
  input logic [1:0] ctrl2dpath_hit,
  input logic ctrl2dpath_tag_match_en,
  input logic ctrl2dpath_tag_match_reset,
  input logic ctrl2dpath_way_sel,
  input logic ctrl2dpath_way_sel_lru,

  output logic [3:0] dpath2ctrl_cachereq_type,
  output logic dpath2ctrl_tag_match_way0,
  output logic dpath2ctrl_tag_match_way1,
  output logic [31:0] dpath2ctrl_cachereq_addr
);

logic [7:0] cachereq_opaque_reg_out;

vc_EnResetReg #(
  .p_nbits(8),
  .p_reset_value(0)
) cachereq_opaque_reg (
    .clk (clk),
    .reset (reset),
    .d (proc2cache_reqstream_msg.opaque),
    .q(cachereq_opaque_reg_out),
    .en(ctrl2dpath_cachereq_en)
);

logic [3:0] cachereq_type_reg_out;

vc_EnResetReg #(
  .p_nbits(4),
  .p_reset_value(0)
) cachereq_type_reg (
    .clk (clk),
    .reset (reset),
    .d (proc2cache_reqstream_msg.type_),
    .q(cachereq_type_reg_out),
    .en(ctrl2dpath_cachereq_en)
);

assign dpath2ctrl_cachereq_type = cachereq_type_reg_out;
 
logic [31:0] cachereq_addr_reg_out;

vc_EnResetReg #(
  .p_nbits(32),
  .p_reset_value(0)
) cachereq_addr_reg (
    .clk (clk),
    .reset (reset),
    .d (proc2cache_reqstream_msg.addr),
    .q(cachereq_addr_reg_out),
    .en(ctrl2dpath_cachereq_en)
);

logic [31:0] cachereq_data_reg_out;

vc_EnResetReg #(
  .p_nbits(32),
  .p_reset_value(0)
) cachereq_data_reg (
    .clk (clk),
    .reset (reset),
    .d (proc2cache_reqstream_msg.data),
    .q(cachereq_data_reg_out),
    .en(ctrl2dpath_cachereq_en)
);

logic [127:0] memresp_data_reg_out;

vc_EnResetReg #(
  .p_nbits(128),
  .p_reset_value(0)
) cachereq_data_reg_2 (
    .clk (clk),
    .reset (reset),
    .d (cache2mem_respstream_msg.data),
    .q(memresp_data_reg_out),
    .en(ctrl2dpath_memresp_en)
);

logic [3:0] wwen_decoder_out;

Wwen_Dec decoder (
  .word_offset(cachereq_addr_reg_out[3:2]),
  .word_enable(wwen_decoder_out)
);

logic [3:0] wwen_mux_out;

vc_Mux2 #(
  .p_nbits(4)
) wwen_mux (
  .in0(wwen_decoder_out),
  .in1(4'hF),
  .sel(ctrl2dpath_ww_mux_sel),
  .out(wwen_mux_out)
);

logic [127:0] repl_data;

assign repl_data = {cachereq_data_reg_out, cachereq_data_reg_out, 
  cachereq_data_reg_out, cachereq_data_reg_out}; 

logic [127:0] write_data_mux_out;
 
vc_Mux2 #(
  .p_nbits(128)
) write_data_mux (
  .in0(repl_data),
  .in1(memresp_data_reg_out),
  .sel(ctrl2dpath_write_data_mux_sel),
  .out(write_data_mux_out)
);

localparam int tag_width = (p_num_banks == 1) ? 25 : 23;

logic [tag_width - 1 : 0] tag;
logic [2:0] index; 
logic [1:0] bank_bits;
logic [1:0] word_offset;

assign bank_bits = cachereq_addr_reg_out[5:4];
 
// Index generation for one bank and four bank configurations 

generate
  if (p_num_banks == 1) begin : one_bank
    assign tag = cachereq_addr_reg_out[31:7];
    assign index = cachereq_addr_reg_out[6:4];
    assign word_offset = cachereq_addr_reg_out[3:2];
  end
  else begin : four_bank
    assign tag = cachereq_addr_reg_out[31:9];
    assign index = cachereq_addr_reg_out[8:6];
    assign word_offset = cachereq_addr_reg_out[3:2];
  end
endgenerate

logic [tag_width - 1 : 0] tag_array_read_data_way0;

logic [tag_width - 1 : 0] tag_array_read_data_way1;

logic tag_array_way0_wen;
logic tag_array_way1_wen;

assign tag_array_way1_wen = way_sel_reg_out ? ctrl2dpath_tag_array_wen : 1'b0;
assign tag_array_way0_wen = way_sel_reg_out ? 1'b0 : ctrl2dpath_tag_array_wen;

// Tag array for way 0 
Tag_Array #(
    .tag_length(tag_width)
) tag_array_way0 (
  .clk(clk),
  .reset(reset),
  .read_en(ctrl2dpath_tag_array_ren),
  .read_addr(index),
  .write_en(tag_array_way0_wen),
  .write_addr(index),
  .write_data(tag),
  .read_data(tag_array_read_data_way0)
);

// Tag array for way 1
Tag_Array #(
    .tag_length(tag_width)
) tag_array_way1 (
  .clk(clk),
  .reset(reset),
  .read_en(ctrl2dpath_tag_array_ren),
  .read_addr(index),
  .write_en(tag_array_way1_wen),
  .write_addr(index),
  .write_data(tag),
  .read_data(tag_array_read_data_way1)
);

logic [127:0] data_array_read_data;


// Data array for both ways
Data_Array data_array (
  .clk(clk),
  .reset(reset),
  .read_en(ctrl2dpath_data_array_ren),
  .read_addr(index),
  .write_word_en(wwen_mux_out),
  .write_en(ctrl2dpath_data_array_wen),
  .way_sel(way_sel_reg_out),
  .write_addr(index),
  .write_data(write_data_mux_out),
  .read_data(data_array_read_data)
);

// Way 0 hit logic 
assign dpath2ctrl_tag_match_way0 = tag_array_read_data_way0 == tag;

// Way 1 hit logic 
assign dpath2ctrl_tag_match_way1 = tag_array_read_data_way1 == tag;
 
logic [31:0] mk_addr_top_out_way0;
logic [31:0] mk_addr_top_out_way1;
logic [31:0] evict_addr_reg_out_way0;
logic [31:0] evict_addr_reg_out_way1;
 

// Memory request address generation for both 1 bank and four bank 
//configurations
generate
if (p_num_banks == 1) begin : one_bank
  assign mk_addr_top_out_way0 = {tag_array_read_data_way0, index, 4'h0};
   assign mk_addr_top_out_way1 = {tag_array_read_data_way1, index, 4'h0};
end
else begin : four_bank
  assign mk_addr_top_out_way0 = {tag_array_read_data_way0, index, bank_bits, 4'h0};
  assign mk_addr_top_out_way1 = {tag_array_read_data_way1, index, bank_bits, 4'h0};
end
endgenerate


vc_EnResetReg #(
  .p_nbits(32),
  .p_reset_value(0)
) evict_addr_reg_way0 (
    .clk (clk),
    .reset (reset),
    .d (mk_addr_top_out_way0),
    .q(evict_addr_reg_out_way0),
    .en(ctrl2dpath_evict_addr_reg_en)
);

vc_EnResetReg #(
  .p_nbits(32),
  .p_reset_value(0)
) evict_addr_reg_way1 (
    .clk (clk),
    .reset (reset),
    .d (mk_addr_top_out_way1),
    .q(evict_addr_reg_out_way1),
    .en(ctrl2dpath_evict_addr_reg_en)
);

logic [31:0] mk_addr_bottom_out;
assign mk_addr_bottom_out = {cachereq_addr_reg_out[31:4], 4'h0};

logic [31:0] memreq_addr_mux_out;

vc_Mux3 #(
  .p_nbits(32)
) memreq_addr_mux (
  .in0(evict_addr_reg_out_way0),
  .in1(evict_addr_reg_out_way1),
  .in2(mk_addr_bottom_out),
  .sel(ctrl2dpath_memreq_addr_mux_sel),
  .out(memreq_addr_mux_out)
);

logic [127:0] read_data_zero_mux_out;

vc_Mux2 #(
  .p_nbits(128)
) read_data_zero_mux (
  .in0(data_array_read_data),
  .in1(128'b0),
  .sel(ctrl2dpath_read_data_zero_mux_sel),
  .out(read_data_zero_mux_out)
);

// Data Array read logic 

logic [127:0] read_data_reg_out;

vc_EnResetReg #(
  .p_nbits(128),
  .p_reset_value(0)
) read_data_reg (
    .clk (clk),
    .reset (reset),
    .d (read_data_zero_mux_out),
    .q(read_data_reg_out),
    .en(ctrl2dpath_read_data_reg_en)
);

logic [31:0] word_sel_mux_out;

vc_Mux4 #(
  .p_nbits(32)
) word_sel_mux (
  .in0(read_data_reg_out[31:0]),
  .in1(read_data_reg_out[63:32]),
  .in2(read_data_reg_out[95:64]),
  .in3(read_data_reg_out[127:96]),
  .sel(word_offset),
  .out(word_sel_mux_out)
);

logic way_sel_reg_out;

logic way_sel_in;

vc_Mux2 #(
  .p_nbits(1)
) evict_addr_mux (
  .in0(ctrl2dpath_way_sel),
  .in1(ctrl2dpath_way_sel_lru),
  .sel(ctrl2dpath_evict_addr_reg_en),
  .out(way_sel_in)
);

vc_EnResetReg #(
  .p_nbits(1),
  .p_reset_value(0)
) way_sel_reg (
    .clk (clk),
    .reset (reset),
    .d (way_sel_in),
    .q (way_sel_reg_out),
    .en (ctrl2dpath_tag_match_en || ctrl2dpath_evict_addr_reg_en)
);

logic hit_reg_out;
logic [1:0] hit_final;

// Latching the hit signal until ready to send to processor 

vc_EnResetReg #(
  .p_nbits(1),
  .p_reset_value(0)
) hit_reg (
    .clk (clk),
    .reset (ctrl2dpath_tag_match_reset || reset),
    .d (ctrl2dpath_hit[0]),
    .q (hit_reg_out),
    .en (ctrl2dpath_tag_match_en)
);

assign hit_final = {1'b0,(dpath2ctrl_cachereq_type == 2) ? 1'b0 : hit_reg_out};

// Cache to Memory interface
assign cache2mem_reqstream_msg.type_ = ctrl2dpath_memreq_type;
assign cache2mem_reqstream_msg.len = 4'b0;
assign cache2mem_reqstream_msg.addr = memreq_addr_mux_out;
assign cache2mem_reqstream_msg.data = read_data_reg_out;
assign cache2mem_reqstream_msg.opaque = 8'b0;

// Cache to Processor interface
assign proc2cache_respstream_msg.opaque = cachereq_opaque_reg_out;
assign proc2cache_respstream_msg.type_ = ctrl2dpath_cacheresp_type;
assign proc2cache_respstream_msg.len = 2'b0;
assign proc2cache_respstream_msg.test = hit_final;
assign proc2cache_respstream_msg.data = word_sel_mux_out;

assign dpath2ctrl_cachereq_addr = cachereq_addr_reg_out;
 
endmodule

`endif
