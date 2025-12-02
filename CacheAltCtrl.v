//=========================================================================
// Alt Blocking Cache Control
//=========================================================================

`ifndef LAB3_MEM_CACHE_ALT_CTRL_V
`define LAB3_MEM_CACHE_ALT_CTRL_V

module lab3_mem_CacheAltCtrl
#(
  parameter p_num_banks = 1
)
(
  input  logic        clk,
  input  logic        reset,

  // Processor <-> Cache Interface

  input  logic        proc2cache_reqstream_val,
  output logic        proc2cache_reqstream_rdy,

  output logic        proc2cache_respstream_val,
  input  logic        proc2cache_respstream_rdy,

  // Dpath <-> Ctrl Interface

  input logic [3:0] dpath2ctrl_cachereq_type,
  input logic [31:0] dpath2ctrl_cachereq_addr,
  input logic dpath2ctrl_tag_match_way0,
  input logic dpath2ctrl_tag_match_way1,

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

  output logic [1:0] ctrl2dpath_memreq_addr_mux_sel,
  output logic [3:0] ctrl2dpath_memreq_type,
  output logic [3:0] ctrl2dpath_cacheresp_type,

  output logic [1:0] ctrl2dpath_hit,

  output logic ctrl2dpath_tag_match_en,
  output logic ctrl2dpath_way_sel,
  output logic ctrl2dpath_way_sel_lru,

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

  localparam rd = 4'd0; //got from vc/mem-msgs, not sure
  localparam wr = 4'd1;
  localparam wr_init = 4'd2;

  localparam int BANK_BITS = (p_num_banks <= 1) ? 0 : $clog2(p_num_banks);

  // Dirty and valid bits for each way
  logic [7:0] dirty_zero, dirty_one;
  logic [7:0] valid_zero, valid_one;

  // LRU bit per set (0 = way0 was used last, 1 = way1 was used last)
  logic [7:0] lru;

  // Current and next FSM state
  logic [4:0] state, next_state;

  // Update state, valid, dirty, and LRU bits
  always_ff @(posedge clk) begin
    if (reset) begin
      state <= STATE_RESET;
      lru   <= 8'd0;
    end
    else begin
      state <= next_state;

      // Mark line dirty on write
      if (next_state == STATE_WRITE_DATA_ACCESS && lru[idx] == 0)
        dirty_zero[idx] <= 1;
      else if (next_state == STATE_WRITE_DATA_ACCESS && lru[idx] == 1)
        dirty_one[idx] <= 1;

      // Mark line valid and clean after refill
      else if (next_state == STATE_REFILL_UPDATE && lru[idx] == 0) begin
        valid_zero[idx] <= 1;
        dirty_zero[idx] <= 0;
      end
      else if (next_state == STATE_REFILL_UPDATE && lru[idx] == 1) begin
        valid_one[idx] <= 1;
        dirty_one[idx] <= 0;
      end

      // Mark line valid and clean on init write
      else if (next_state == STATE_INIT_DATA_ACCESS && lru[idx] == 0) begin
        valid_zero[idx] <= 1;
        dirty_zero[idx] <= 0;
      end
      else if (next_state == STATE_INIT_DATA_ACCESS && lru[idx] == 1) begin
        valid_one[idx] <= 1;
        dirty_one[idx] <= 0;
      end
    end

    // Update LRU on hit
    if (state == STATE_TAG_CHECK) begin
      if (ctrl2dpath_hit_zero)
        lru[idx] <= 1;
      else if (ctrl2dpath_hit_one)
        lru[idx] <= 0;
    end

    // Flip LRU after a refill 
    if (state == STATE_REFILL_UPDATE)
      lru[idx] <= !lru[idx];
  end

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
    ctrl2dpath_memreq_type            = ctrl2dpath_memreq_type_in;
    cache2mem_reqstream_val           = cache2mem_reqstream_val_in;
    cache2mem_respstream_rdy          = cache2mem_respstream_rdy_in;
end
endtask

  //output logic

  always_comb begin
    case(state)
      STATE_RESET : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    1,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,  4'd0, 0, 0 );
      end
      STATE_IDLE : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 1,    0,    1,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,  4'd0, 0, 0 );
      end
      STATE_TAG_CHECK : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    1,    0,    1,    1,    0,  4'd0, 0, 0 );
      end
      STATE_INIT_DATA_ACCESS : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    1,    0,    1,    0,    0,    0,  4'd2, 0, 0 );
      end
      STATE_READ_DATA_ACCESS : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    1,    0,    0,    0,    0,    1,    0,  4'd0, 0, 0 );
      end
      STATE_WRITE_DATA_ACCESS : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    1,    0,    1,    0,    0,    0,  4'd0, 0, 0 );
      end
      STATE_REFILL_REQUEST : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    1,    1,    0,  4'd0, 1, 0 );
      end
      STATE_REFILL_WAIT : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,  4'd0, 0, 1 );
      end
      STATE_REFILL_UPDATE : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    1,   1,    0,    1,    0,    1,    0,    0,    0,  4'd0, 0, 0 );
      end
      STATE_EVICT_PREPARE : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    1,    0,    1,    0,    0,    1,    1,  4'd0, 0, 0 );
      end
      STATE_EVICT_REQUEST : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,  4'd1, 1, 0 );
      end
      STATE_EVICT_WAIT : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,  4'd0, 0, 1 );
      end
      STATE_WAIT : begin
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    1,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,  4'd0, 0, 0 );
      end

      default : begin 
        //  pr   resp  cach  mem   wr   ww   data  data  tag   tag   rd    rd    evict mem   mem mem
        //  rdy  val   req   resp  data mux  ren   wen   ren   wen   zero  reg   addr  type  val rdy
        cs( 0,    0,    0,    1,    0,   0,    0,    0,    0,    0,    0,    0,    0,  4'd0, 0, 0 );
      end
    endcase
  end

  // Extract index bits from address
  logic [2:0] idx;
  assign idx = dpath2ctrl_cachereq_addr[6 + BANK_BITS : 4 + BANK_BITS];

  // Hit signals for each way
  logic ctrl2dpath_hit_zero;
  logic ctrl2dpath_hit_one;

  // Hit/miss and way selection logic
  always_comb begin
    // Determine hit for each way
    ctrl2dpath_hit_zero = (dpath2ctrl_tag_match_way0 && valid_zero[idx]) ? 1'b1 : 1'b0;
    ctrl2dpath_hit_one  = (dpath2ctrl_tag_match_way1 && valid_one[idx]) ? 1'b1 : 1'b0;

    // Overall hit flag
    ctrl2dpath_hit = (ctrl2dpath_hit_one || ctrl2dpath_hit_zero) ? 2'b1 : 2'b0;

    // Way selection 
    if (ctrl2dpath_hit_one)
      ctrl2dpath_way_sel = 1;
    else if (ctrl2dpath_hit_zero)
      ctrl2dpath_way_sel = 0;
    else
      ctrl2dpath_way_sel = lru[idx];

    // LRU tracking
    ctrl2dpath_way_sel_lru = lru[idx];

    // Memory address mux select 
    if (state == STATE_EVICT_REQUEST)
      ctrl2dpath_memreq_addr_mux_sel = lru[idx] ? 1 : 0;
    else
      ctrl2dpath_memreq_addr_mux_sel = 2;
  end

  // Pass through request type to response
  assign ctrl2dpath_cacheresp_type = dpath2ctrl_cachereq_type;

  // Tag match enable/reset controls
  assign ctrl2dpath_tag_match_en    = (state == STATE_TAG_CHECK);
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
        if (ctrl2dpath_hit[0] && dpath2ctrl_cachereq_type == rd) // read hit
            next_state = STATE_READ_DATA_ACCESS;
        else if (ctrl2dpath_hit[0] && dpath2ctrl_cachereq_type == wr)  // write hit
            next_state = STATE_WRITE_DATA_ACCESS;
        else if (dpath2ctrl_cachereq_type == wr_init) // write init, ignore valid
            next_state = STATE_INIT_DATA_ACCESS;
        else if (!ctrl2dpath_hit[0] && (lru[idx] ? !dirty_one[idx] : !dirty_zero[idx])) // miss & clean
            next_state = STATE_REFILL_REQUEST;
        else if (!ctrl2dpath_hit[0] && (lru[idx] ? dirty_one[idx] : dirty_zero[idx])) // miss & dirty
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
