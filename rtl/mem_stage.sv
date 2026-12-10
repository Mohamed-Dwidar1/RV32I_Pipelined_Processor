// =============================================================================
// mem_stage.sv - Data memory stage (Phase 3).
//
//   alu_result (vaddr) -> TLB -> paddr -> cache -> dmem (with latency)
//
// - TLB miss : a small page walker reads a single-level page table
//              (pt_ppn[], identity-mapped so results match the golden model),
//              takes WALK_LAT cycles, then refills the TLB.
// - Cache    : see cache.sv (direct-mapped, write-through, write-allocate).
// - dmem     : word accesses with MEM_LAT cycles latency so the cache has
//              something to hide (dmem itself is zero-latency).
// - mem_stall: HIGH while the memory instruction in this stage is not done.
//              core_top / hazard_unit must freeze the pipeline while it is 1.
// - Load byte/half select + sign/zero extension is done here.
// =============================================================================
module mem_stage import rv32i_pkg::*; #(
    parameter int MEM_LAT    = 3,    // backing-memory latency per word (cycles)
    parameter int WALK_LAT   = 2,    // page-table-walk latency (cycles)
    parameter int PT_ENTRIES = 16    // page table covers VPN 0..PT_ENTRIES-1
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        valid,
    input  ctrl_t       ctrl,
    input  logic [31:0] alu_result,   // Byte address (virtual)
    input  logic [31:0] store_data,
    output logic [31:0] mem_rdata,
    output logic        mem_stall
);

    logic req_active;
    assign req_active = valid && (ctrl.mem_read || ctrl.mem_write);

    // ---------------- TLB ----------------
    logic        tlb_hit;
    logic [31:0] paddr;
    logic        refill_en;
    logic [19:0] refill_vpn, refill_ppn;

    tlb #(.ENTRIES(8), .PAGE_BITS(12)) tlb_inst (
        .clk         (clk),
        .rst_n       (rst_n),
        .lookup_valid(req_active),
        .vaddr       (alu_result),
        .tlb_hit     (tlb_hit),
        .paddr       (paddr),
        .refill_en   (refill_en),
        .refill_vpn  (refill_vpn),
        .refill_ppn  (refill_ppn)
    );

    // ---------------- page table + walker ----------------
    // Identity mapping: PPN = VPN. Out-of-range VPNs are also identity.
    logic [19:0] pt_ppn [PT_ENTRIES];
    initial begin
        for (int i = 0; i < PT_ENTRIES; i++) pt_ppn[i] = 20'(i);
    end

    typedef enum logic {W_IDLE, W_WALK} walk_t;
    walk_t       walk_state;
    logic [7:0]  walk_cnt;
    logic [19:0] walk_vpn;
    logic [19:0] walk_ppn;

    logic [31:0] tlb_miss_count;
    logic [31:0] tlb_access_count;

    always_comb begin
        if (walk_vpn < 20'(PT_ENTRIES))
            walk_ppn = pt_ppn[walk_vpn[$clog2(PT_ENTRIES)-1:0]];
        else
            walk_ppn = walk_vpn;
    end

    assign refill_en  = (walk_state == W_WALK) && (walk_cnt == 8'(WALK_LAT - 1));
    assign refill_vpn = walk_vpn;
    assign refill_ppn = walk_ppn;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            walk_state       <= W_IDLE;
            walk_cnt         <= '0;
            walk_vpn         <= '0;
            tlb_miss_count   <= 32'd0;
            tlb_access_count <= 32'd0;
        end else begin
            if (req_active && !mem_stall) tlb_access_count <= tlb_access_count + 32'd1;
            case (walk_state)
                W_IDLE: begin
                    if (req_active && !tlb_hit) begin
                        walk_state     <= W_WALK;
                        walk_cnt       <= '0;
                        walk_vpn       <= alu_result[31:12];
                        tlb_miss_count <= tlb_miss_count + 32'd1;
                    end
                end
                W_WALK: begin
                    if (refill_en) walk_state <= W_IDLE;
                    else           walk_cnt   <= walk_cnt + 8'd1;
                end
                default: walk_state <= W_IDLE;
            endcase
        end
    end

    // ---------------- cache ----------------
    logic [31:0] c_rdata;
    logic        c_ready;
    logic        m_valid, m_we, m_ready;
    logic [31:0] m_addr, m_wdata, m_rdata;
    
       logic [31:0] c_hits, c_misses;

    cache #(.NUM_SETS(16), .BLOCK_SIZE(16), .ASSOC(1)) cache_inst (
        .clk           (clk),
        .rst_n         (rst_n),
        .req_valid     (req_active && tlb_hit),
        .req_we        (ctrl.mem_write),
        .req_addr      (paddr),
        .req_wdata     (store_data),
        .req_size      (ctrl.mem_size),
        .resp_rdata    (c_rdata),
        .resp_ready    (c_ready),
        .mem_req_valid (m_valid),
        .mem_req_we    (m_we),
        .mem_req_addr  (m_addr),
        .mem_req_wdata (m_wdata),
        .mem_resp_rdata(m_rdata),
        .mem_resp_ready(m_ready),
        .hit_count     (c_hits),
        .miss_count    (c_misses)
    );

    // ---------------- backing memory with latency ----------------
    logic [7:0] lat_cnt;
    assign m_ready = m_valid && (lat_cnt >= 8'(MEM_LAT - 1));

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)                      lat_cnt <= '0;
        else if (m_valid && !m_ready)    lat_cnt <= lat_cnt + 8'd1;
        else                             lat_cnt <= '0;
    end

    dmem #(.BYTES(16384)) dmem_inst (
        .clk        (clk),
        .addr       (m_addr),
        .wdata      (m_wdata),
        .we         (m_valid && m_we && m_ready),
        .size       (2'b10),            // always full-word to/from the cache
        .is_unsigned(1'b0),
        .rdata      (m_rdata)
    );

    // ---------------- stall ----------------
    assign mem_stall = req_active && !(tlb_hit && c_ready);

    // ---------------- load data select + extension ----------------
    logic [31:0] shifted;
    assign shifted = c_rdata >> (8 * alu_result[1:0]);

    always_comb begin
        unique case (ctrl.mem_size)
            2'b00:   mem_rdata = ctrl.mem_unsigned ? {24'd0, shifted[7:0]}
                                                   : {{24{shifted[7]}},  shifted[7:0]};
            2'b01:   mem_rdata = ctrl.mem_unsigned ? {16'd0, shifted[15:0]}
                                                   : {{16{shifted[15]}}, shifted[15:0]};
            default: mem_rdata = c_rdata;
        endcase
    end
 final $display("CACHE: hits=%0d misses=%0d | TLB: accesses=%0d misses=%0d",
                   c_hits, c_misses, tlb_access_count, tlb_miss_count);

endmodule : mem_stage
