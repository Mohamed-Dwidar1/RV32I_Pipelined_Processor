// =============================================================================
// tlb.sv - Phase 3: fully-associative TLB with FIFO replacement.
//
// - Same ports as the starter stub.
// - Lookup is combinational: tlb_hit / paddr are valid in the same cycle.
// - On a miss the page walker (inside mem_stage.sv) asserts refill_en with
//   refill_vpn / refill_ppn; the entry is written at the next clock edge.
// - If the VPN is already present, that entry is updated in place.
// =============================================================================
module tlb #(
    parameter int ENTRIES   = 8,
    parameter int PAGE_BITS = 12   // 4 KB pages
) (
    input  logic        clk,
    input  logic        rst_n,

    // Translation lookup
    input  logic        lookup_valid,
    input  logic [31:0] vaddr,
    output logic        tlb_hit,
    output logic [31:0] paddr,

    // Refill interface (from hardware page walker)
    input  logic        refill_en,
    input  logic [31-PAGE_BITS:0] refill_vpn,
    input  logic [31-PAGE_BITS:0] refill_ppn
);

    localparam int VPN_BITS = 32 - PAGE_BITS;
    localparam int PTR_BITS = $clog2(ENTRIES);

    logic [VPN_BITS-1:0] vpn_arr [ENTRIES];
    logic [VPN_BITS-1:0] ppn_arr [ENTRIES];
    logic [ENTRIES-1:0]  vld;
    logic [PTR_BITS-1:0] fifo_ptr;

    // ---------------- lookup ----------------
    logic [VPN_BITS-1:0] lk_vpn;
    logic [ENTRIES-1:0]  match;
    logic [VPN_BITS-1:0] sel_ppn;

    assign lk_vpn = vaddr[31:PAGE_BITS];

    always_comb begin
        sel_ppn = '0;
        for (int i = 0; i < ENTRIES; i++) begin
            match[i] = vld[i] && (vpn_arr[i] == lk_vpn);
            if (match[i]) sel_ppn = ppn_arr[i];
        end
    end

    assign tlb_hit = lookup_valid && (|match);
    assign paddr   = tlb_hit ? {sel_ppn, vaddr[PAGE_BITS-1:0]} : vaddr;

    // ---------------- refill ----------------
    logic                r_found;
    logic [PTR_BITS-1:0] r_idx;

    always_comb begin
        r_found = 1'b0;
        r_idx   = fifo_ptr;
        for (int i = 0; i < ENTRIES; i++) begin
            if (vld[i] && (vpn_arr[i] == refill_vpn)) begin
                r_found = 1'b1;
                r_idx   = PTR_BITS'(i);
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            vld      <= '0;
            fifo_ptr <= '0;
        end else if (refill_en) begin
            vpn_arr[r_idx] <= refill_vpn;
            ppn_arr[r_idx] <= refill_ppn;
            vld[r_idx]     <= 1'b1;
            if (!r_found) begin
                if (fifo_ptr == PTR_BITS'(ENTRIES - 1)) fifo_ptr <= '0;
                else                                    fifo_ptr <= fifo_ptr + 1'b1;
            end
        end
    end

endmodule : tlb

