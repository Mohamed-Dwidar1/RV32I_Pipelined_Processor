// branch_predictor.sv: 2-bit counters (BHT) + target buffer (BTB)
module branch_predictor #(
    parameter int ENTRIES = 64
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [31:0] fetch_pc,
    output logic        pred_taken,
    output logic [31:0] pred_target,
    input  logic        update_en,
    input  logic [31:0] update_pc,
    input  logic        update_taken,
    input  logic [31:0] update_target
);

  localparam int IDX = $clog2(ENTRIES);
  localparam int TAG = 32 - IDX - 2;

  logic           valid_q  [ENTRIES]; // is this entry used?
  logic [TAG-1:0] tag_q    [ENTRIES]; // which branch owns it?
  logic [31:0]    target_q [ENTRIES]; // where does it jump?
  logic [1:0]     count_q  [ENTRIES]; // 0,1 = not taken; 2,3 = taken

  logic [IDX-1:0] f_idx, u_idx;
  logic [TAG-1:0] f_tag, u_tag;
  assign f_idx = fetch_pc[IDX+1:2];
  assign f_tag = fetch_pc[31:IDX+2];
  assign u_idx = update_pc[IDX+1:2];
  assign u_tag = update_pc[31:IDX+2];

  // Guess
`ifdef STATIC_PRED
  assign pred_taken = 1'b0;
`else
  assign pred_taken = valid_q[f_idx] && (tag_q[f_idx] == f_tag) && count_q[f_idx][1];
`endif
  assign pred_target = target_q[f_idx];

  // Learn from the real result
  logic hit;
  assign hit = valid_q[u_idx] && (tag_q[u_idx] == u_tag);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < ENTRIES; i++) begin
        valid_q[i]  <= 1'b0;
        tag_q[i]    <= '0;
        target_q[i] <= 32'd0;
        count_q[i]  <= 2'b01;
      end
    end else if (update_en) begin
      valid_q[u_idx]  <= 1'b1;
      tag_q[u_idx]    <= u_tag;
      target_q[u_idx] <= update_target;
      if (!hit)
        count_q[u_idx] <= update_taken ? 2'b10 : 2'b01;
      else if (update_taken && count_q[u_idx] != 2'b11)
        count_q[u_idx] <= count_q[u_idx] + 2'b01;
      else if (!update_taken && count_q[u_idx] != 2'b00)
        count_q[u_idx] <= count_q[u_idx] - 2'b01;
    end
  end

endmodule : branch_predictor
