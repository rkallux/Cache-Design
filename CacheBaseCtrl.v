//=========================================================================
// Base Blocking Cache Control
//=========================================================================

`ifndef LAB3_MEM_CACHE_BASE_CTRL_V
`define LAB3_MEM_CACHE_BASE_CTRL_V

module lab3_mem_CacheBaseCtrl
#(
  parameter p_num_banks = 1
)
(
  input  logic        clk,
  input  logic        reset,

  // Processor <-> Cache Interface

  input  logic        proc2cache_reqstream_val, 
  output logic        proc2cache_reqstream_rdy, //in idle state make this 1 to make the cache ready to accept processor request

  output logic        proc2cache_respstream_val,  //in wait state make this 1 to make output valid
  input  logic        proc2cache_respstream_rdy, //in wait state if not rdy then go to idle

  // Dpath <-> Ctrl Interface

  input logic [3:0] dpath2ctrl_cachereq_type,
  input logic [31:0] dpath2ctrl_cachereq_addr,
  input logic dpath2ctrl_tag_match,

  output logic ctrl2dpath_cachereq_en,
  output logic ctrl2dpath_memresp_en,
  output logic ctrl2dpath_write_data_mux_sel,

  output logic ctrl2dpath_ww_mux_sel,

  output logic ctrl2dpath_data_array_ren,
  output logic ctrl2dpath_data_array_wen,
  output logic ctrl2dpath_tag_array_ren,
  output logic ctrl2dpath_tag_array_wen,

  output logic ctrl2dpath_read_data_zero_mux_sel,
  output logic ctrl2dpath_read_data_reg_en,

  output logic ctrl2dpath_evict_addr_reg_en,

  output logic ctrl2dpath_memreq_addr_mux_sel,
  output logic [3:0] ctrl2dpath_memreq_type,
  output logic [3:0] ctrl2dpath_cacheresp_type,

  output logic [1:0] ctrl2dpath_hit,

  output logic ctrl2dpath_tag_match_en,
  output logic ctrl2dpath_tag_match_reset,

  // Cache <-> Memory Interface

  output logic        cache2mem_reqstream_val,
  input  logic        cache2mem_reqstream_rdy,

  input  logic        cache2mem_respstream_val,
  output logic        cache2mem_respstream_rdy

);

  //----------------------------------------------------------------------
  // State Definitions
  //----------------------------------------------------------------------

  localparam STATE_RESET             = 5'd12;
  localparam STATE_IDLE              = 5'd0;
  localparam STATE_TAG_CHECK         = 5'd1;
  localparam STATE_INIT_DATA_ACCESS  = 5'd2;
  localparam STATE_READ_DATA_ACCESS  = 5'd3;
  localparam STATE_WRITE_DATA_ACCESS = 5'd4;
  localparam STATE_REFILL_REQUEST    = 5'd5;
  localparam STATE_REFILL_WAIT       = 5'd6;
  localparam STATE_REFILL_UPDATE     = 5'd7;
  localparam STATE_EVICT_PREPARE     = 5'd8;
  localparam STATE_EVICT_REQUEST     = 5'd9;
  localparam STATE_EVICT_WAIT        = 5'd10;
  localparam STATE_WAIT              = 5'd11;

  localparam rd = 4'd0; 
  localparam wr = 4'd1;
  localparam wr_init = 4'd2;

  localparam int BANK_BITS = (p_num_banks <= 1) ? 0 : $clog2(p_num_banks);


  // Dirty and valid bits for each cache line (indexed by idx)
  logic [15:0] dirty;
  logic [15:0] valid;

  // Current and next FSM state
  logic [4:0] state, next_state;

  // Update state, valid, and dirty bits
  always_ff @(posedge clk) begin
    if (reset) begin
      state <= STATE_RESET;
      valid <= 16'd0;
      dirty <= 16'd0;
    end
    else begin
      state <= next_state;

      // Mark line dirty on write
      if (next_state == STATE_WRITE_DATA_ACCESS)
        dirty[idx] <= 1;

      // Mark line valid and clean after refill or init
      else if (next_state == STATE_REFILL_UPDATE || 
               next_state == STATE_INIT_DATA_ACCESS) begin
        valid[idx] <= 1;
        dirty[idx] <= 0;
      end
    end
  end

//Output logic

// Task to set all control signals at once
task cs(
    input logic proc2cache_reqstream_rdy_in,
    input logic proc2cache_respstream_val_in,
    input logic ctrl2dpath_cachereq_en_in,
    input logic ctrl2dpath_memresp_en_in,
    input logic ctrl2dpath_write_data_mux_sel_in,
    input logic ctrl2dpath_ww_mux_sel_in,
    input logic ctrl2dpath_data_array_ren_in,
    input logic ctrl2dpath_data_array_wen_in,
    input logic ctrl2dpath_tag_array_ren_in,
    input logic ctrl2dpath_tag_array_wen_in,
    input logic ctrl2dpath_read_data_zero_mux_sel_in,
    input logic ctrl2dpath_read_data_reg_en_in,
    input logic ctrl2dpath_evict_addr_reg_en_in,
    input logic ctrl2dpath_memreq_addr_mux_sel_in,
    input logic [3:0] ctrl2dpath_memreq_type_in,
    input logic cache2mem_reqstream_val_in,
    input logic cache2mem_respstream_rdy_in
);
begin
    proc2cache_reqstream_rdy      = proc2cache_reqstream_rdy_in;
    proc2cache_respstream_val     = proc2cache_respstream_val_in;
    ctrl2dpath_cachereq_en        = ctrl2dpath_cachereq_en_in;
    ctrl2dpath_memresp_en         = ctrl2dpath_memresp_en_in;
    ctrl2dpath_write_data_mux_sel = ctrl2dpath_write_data_mux_sel_in;
    ctrl2dpath_ww_mux_sel         = ctrl2dpath_ww_mux_sel_in;
    ctrl2dpath_data_array_ren     = ctrl2dpath_data_array_ren_in;
    ctrl2dpath_data_array_wen     = ctrl2dpath_data_array_wen_in;
    ctrl2dpath_tag_array_ren      = ctrl2dpath_tag_array_ren_in;
    ctrl2dpath_tag_array_wen      = ctrl2dpath_tag_array_wen_in;
    ctrl2dpath_read_data_zero_mux_sel = ctrl2dpath_read_data_zero_mux_sel_in;
    ctrl2dpath_read_data_reg_en       = ctrl2dpath_read_data_reg_en_in;
    ctrl2dpath_evict_addr_reg_en      = ctrl2dpath_evict_addr_reg_en_in;
    ctrl2dpath_memreq_addr_mux_sel    = ctrl2dpath_memreq_addr_mux_sel_in;
    ctrl2dpath_memreq_type            = ctrl2dpath_memreq_type_in;
    cache2mem_reqstream_val           = cache2mem_reqstream_val_in;
    cache2mem_respstream_rdy          = cache2mem_respstream_rdy_in;
end
endtask
  
  always_comb begin
    case(state)
      STATE_RESET : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    1,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,    1,   4'd0, 0, 0 );
      end
      STATE_IDLE : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 1,    0,    1,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,    1,   4'd0, 0, 0 );
      end
      STATE_TAG_CHECK : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    1,    0,    1,    1,    0,    1,   4'd0, 0, 0 );
      end
      STATE_INIT_DATA_ACCESS : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    1,    0,    1,    0,    0,    0,    1,   4'd2, 0, 0 );
      end
      STATE_READ_DATA_ACCESS : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    1,    0,    0,    0,    0,    1,    0,    1,   4'd0, 0, 0 );
      end
      STATE_WRITE_DATA_ACCESS : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    1,    0,    1,    0,    0,    0,    1,   4'd0, 0, 0 );
      end
      STATE_REFILL_REQUEST : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    1,    1,    0,    1,   4'd0, 1, 0 );
      end
      STATE_REFILL_WAIT : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,    1,   4'd0, 0, 1 );
      end
      STATE_REFILL_UPDATE : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    1,   1,    0,    1,    0,    1,    0,    0,    0,    1,   4'd0, 0, 0 );
      end
      STATE_EVICT_PREPARE : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    1,    0,    1,    0,    0,    1,    1,    0,   4'd0, 0, 0 );
      end
      STATE_EVICT_REQUEST : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,    0,   4'd1, 1, 0 );
      end
      STATE_EVICT_WAIT : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,    0,   4'd0, 0, 1 );
      end
      STATE_WAIT : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    1,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,    1,   4'd0, 0, 0 );
      end

      default : begin 
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,    0,   4'd0, 0, 0 );
      end
    endcase
  end

  //combinationally get the idx bits
  logic [3:0] idx;
  assign idx = dpath2ctrl_cachereq_addr [7+BANK_BITS:4+BANK_BITS];

  //assign hit/miss
  always_comb begin
    ctrl2dpath_hit = (dpath2ctrl_tag_match && valid[idx]) ? 2'b1 : 2'b0;
  end

  //assign ctrl2dpath_cacheresp_type
  assign ctrl2dpath_cacheresp_type = dpath2ctrl_cachereq_type;

  //ctrl2dpath_tag_match_en
  assign ctrl2dpath_tag_match_en = (state == STATE_TAG_CHECK);
  assign ctrl2dpath_tag_match_reset = (next_state == STATE_IDLE);

  //Next_state logic

  always_comb begin
    next_state = state;
    case(state) 
      STATE_RESET : begin
        next_state = STATE_IDLE;
      end 
      STATE_IDLE : begin
        next_state = ((proc2cache_reqstream_val && proc2cache_reqstream_rdy) ? STATE_TAG_CHECK : STATE_IDLE);
      end
      STATE_TAG_CHECK: begin
        if (ctrl2dpath_hit[0] && dpath2ctrl_cachereq_type == rd)       // read hit
            next_state = STATE_READ_DATA_ACCESS;
        else if (ctrl2dpath_hit[0] && dpath2ctrl_cachereq_type == wr)  // write hit
            next_state = STATE_WRITE_DATA_ACCESS;
        else if (dpath2ctrl_cachereq_type == wr_init) // write init, ignore valid
            next_state = STATE_INIT_DATA_ACCESS;
        else if (!ctrl2dpath_hit[0] && dirty[idx] == 0) // miss & clean
            next_state = STATE_REFILL_REQUEST;
        else if (!ctrl2dpath_hit[0] && dirty[idx] == 1) // miss & dirty
            next_state = STATE_EVICT_PREPARE;
      end
      STATE_INIT_DATA_ACCESS : begin
        next_state = STATE_WAIT;
      end
      STATE_READ_DATA_ACCESS : begin
        next_state = STATE_WAIT;
      end
      STATE_WRITE_DATA_ACCESS : begin
        next_state = STATE_WAIT;
      end
      STATE_REFILL_REQUEST : begin
        next_state = ((cache2mem_reqstream_rdy && cache2mem_reqstream_val) ? STATE_REFILL_WAIT : STATE_REFILL_REQUEST);
      end
      STATE_REFILL_WAIT : begin
        next_state = ((cache2mem_respstream_val && cache2mem_respstream_rdy) ? STATE_REFILL_UPDATE : STATE_REFILL_WAIT);
      end
      STATE_REFILL_UPDATE : begin
        if (dpath2ctrl_cachereq_type == rd)       // read 
            next_state = STATE_READ_DATA_ACCESS;
        else if (dpath2ctrl_cachereq_type == wr)  // write 
            next_state = STATE_WRITE_DATA_ACCESS;
        
      end
      STATE_EVICT_PREPARE : begin
        next_state = STATE_EVICT_REQUEST;
      end
      STATE_EVICT_REQUEST : begin
        next_state = (cache2mem_reqstream_rdy ? STATE_EVICT_WAIT : STATE_EVICT_REQUEST);
      end
      STATE_EVICT_WAIT : begin
        next_state = (cache2mem_respstream_val ? STATE_REFILL_REQUEST : STATE_EVICT_WAIT);
      end
      STATE_WAIT : begin
        next_state = ((proc2cache_respstream_rdy && proc2cache_respstream_val) ? STATE_IDLE : STATE_WAIT);
      end

      default : begin 
        next_state = STATE_IDLE;
      end
    endcase
  end

endmodule

`endif
