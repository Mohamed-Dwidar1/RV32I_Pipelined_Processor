// ============================================================
// cache.sv — PHASE 3: Direct-Mapped Data Cache
// ------------------------------------------------------------
// - Direct-mapped (ASSOC = 1 only), BLOCK_SIZE bytes per line
// - Write-through + write-allocate
// - Misses refill the whole line, one word at a time, from the
//   backing memory (each word waits for mem_resp_ready)
// - resp_ready = 0 means "stall the pipeline"
// - resp_rdata is shifted so the requested byte/half/word is in
//   the LSBs. Sign/zero extension is done by mem_stage.
// - Assumes naturally aligned accesses (as RV32I code normally is)
// - Counters: hit_count, miss_count (extra output ports)
// ============================================================
module cache #(
    parameter int NUM_SETS   = 16,
    parameter int BLOCK_SIZE = 16, // bytes per cache line
    parameter int ASSOC      = 1   // 1 = direct-mapped (2-way not implemented)
) (
    input  logic        clk,
    input  logic        rst_n,

    // CPU-side request interface
    input  logic        req_valid,
    input  logic        req_we,
    input  logic [31:0] req_addr,
    input  logic [31:0] req_wdata,
    input  logic [1:0]  req_size,
    output logic [31:0] resp_rdata,
    output logic        resp_ready,

    // Backing-memory interface (word wide)
    output logic        mem_req_valid,
    output logic        mem_req_we,
    output logic [31:0] mem_req_addr,
    output logic [31:0] mem_req_wdata,
    input  logic [31:0] mem_resp_rdata,
    input  logic        mem_resp_ready,

    // Performance counters
    output logic [31:0] hit_count,
    output logic [31:0] miss_count
);

  generate
    if (ASSOC != 1) begin : g_assoc_check
      $error("cache.sv: only ASSOC=1 (direct-mapped) is implemented");
    end
  endgenerate

  localparam int WORDS  = BLOCK_SIZE / 4;
  localparam int OFF_W  = $clog2(BLOCK_SIZE);
  localparam int WOFF_W = $clog2(WORDS);
  localparam int IDX_W  = $clog2(NUM_SETS);
  localparam int TAG_W  = 32 - OFF_W - IDX_W;

  // ---------------- storage ----------------
  logic [TAG_W-1:0] tag_arr   [NUM_SETS];
  logic             valid_arr [NUM_SETS];
  logic [31:0]      data_arr  [NUM_SETS][WORDS];

  // ---------------- address decode ----------------
  logic [TAG_W-1:0]  req_tag;
  logic [IDX_W-1:0]  index;
  logic [WOFF_W-1:0] woff;
  logic [1:0]        boff;

  assign req_tag = req_addr[31:OFF_W+IDX_W];
  assign index   = req_addr[OFF_W+IDX_W-1:OFF_W];
  assign woff    = req_addr[OFF_W-1:2];
  assign boff    = req_addr[1:0];

  logic        hit;
  logic [31:0] cur_word;

  assign hit      = valid_arr[index] && (tag_arr[index] == req_tag);
  assign cur_word = data_arr[index][woff];

  // Read data: requested bytes moved to the LSBs
  assign resp_rdata = cur_word >> (boff * 8);

  // ---------------- store merge (byte / half / word) ----------------
  logic [31:0] wmask;
  logic [31:0] merged;

  always_comb begin
    unique case (req_size)
      2'b00:   wmask = 32'h0000_00FF;
      2'b01:   wmask = 32'h0000_FFFF;
      default: wmask = 32'hFFFF_FFFF;
    endcase
  end

  assign merged = (cur_word & ~(wmask << (boff * 8)))
                | ((req_wdata & wmask) << (boff * 8));

  // ---------------- FSM ----------------
  typedef enum logic [1:0] {S_IDLE, S_REFILL, S_WRITE} state_t;
  state_t state;

  logic [WOFF_W-1:0] rcnt;          // word counter during refill
  logic [31:0]       miss_addr_q;   // latched address of the missing access
  logic [31:0]       wr_addr_q;     // word-aligned address for write-through
  logic [31:0]       wr_data_q;     // merged word for write-through
  logic [31:0]       acc_count;     // completed accesses

  /* verilator lint_off UNUSEDSIGNAL */
  logic [IDX_W-1:0] miss_idx;
  logic [TAG_W-1:0] miss_tag;
  /* verilator lint_on UNUSEDSIGNAL */

  assign miss_idx = miss_addr_q[OFF_W+IDX_W-1:OFF_W];
  assign miss_tag = miss_addr_q[31:OFF_W+IDX_W];

   logic [31:0] miss_cnt_q;
  logic        after_refill_q;   // NEW: true for the retry cycle right after a refill completes

  assign miss_count = miss_cnt_q;
  assign hit_count  = acc_count;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state          <= S_IDLE;
      rcnt           <= '0;
      acc_count      <= 32'd0;
      miss_cnt_q     <= 32'd0;
      after_refill_q <= 1'b0;
      for (int i = 0; i < NUM_SETS; i++) begin
        valid_arr[i] <= 1'b0;
      end
    end else begin
      unique case (state)
        S_IDLE: begin
          if (req_valid) begin
            if (hit) begin
              if (!after_refill_q) begin
                acc_count <= acc_count + 32'd1;   // count only the FIRST time this access completes
              end
              after_refill_q <= 1'b0;
              if (req_we) begin
                data_arr[index][woff] <= merged;      // update line
                wr_addr_q             <= {req_addr[31:2], 2'b00};
                wr_data_q             <= merged;
                state                 <= S_WRITE;     // write-through
              end
            end else begin
              miss_cnt_q       <= miss_cnt_q + 32'd1;
              miss_addr_q      <= req_addr;
              rcnt             <= '0;
              valid_arr[index] <= 1'b0;               // line is being replaced
              after_refill_q   <= 1'b0;
              state            <= S_REFILL;
            end
          end
        end

        S_REFILL: begin
          if (mem_resp_ready) begin
            data_arr[miss_idx][rcnt] <= mem_resp_rdata;
            if (rcnt == WOFF_W'(WORDS - 1)) begin
              tag_arr[miss_idx]   <= miss_tag;
              valid_arr[miss_idx] <= 1'b1;
              after_refill_q      <= 1'b1;   // mark next S_IDLE pass as a retry, not a new hit
              state               <= S_IDLE;
            end else begin
              rcnt <= rcnt + 1'b1;
            end
          end
        end

        S_WRITE: begin
          after_refill_q <= 1'b0;
          if (mem_resp_ready) state <= S_IDLE;
        end

        default: begin
          after_refill_q <= 1'b0;
          state          <= S_IDLE;
        end
      endcase
    end
  end

  // ---------------- outputs ----------------
  always_comb begin
    mem_req_valid = 1'b0;
    mem_req_we    = 1'b0;
    mem_req_addr  = 32'd0;
    mem_req_wdata = 32'd0;
    resp_ready    = 1'b1;

    unique case (state)
      S_IDLE: begin
        // Only read hits (or no request) complete in this state
        resp_ready = !req_valid || (hit && !req_we);
      end
      S_REFILL: begin
        resp_ready    = 1'b0;
        mem_req_valid = 1'b1;
        mem_req_addr  = {miss_addr_q[31:OFF_W], rcnt, 2'b00};
      end
      S_WRITE: begin
        resp_ready    = mem_resp_ready;
        mem_req_valid = 1'b1;
        mem_req_we    = 1'b1;
        mem_req_addr  = wr_addr_q;
        mem_req_wdata = wr_data_q;
      end
      default: ;
    endcase
  end

endmodule : cache
