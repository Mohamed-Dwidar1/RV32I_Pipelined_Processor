// ============================================================
// tb_core.sv — Verilator 5+ self-checking testbench harness.
//
// Loads a .hex program into instruction memory, dumps waveforms
// to dump.vcd, writes retirement traces to retire_log.txt, and
// halts cleanly when EBREAK retires (or after MAX_CYCLES).
//
// Log format (matches sw/golden_model.py):
//   <pc_hex> R <rd_dec> <wdata_hex>          (reg writes, rd != 0)
//   <pc_hex> M <addr_hex> <data_hex> <size>  (stores)
// ============================================================
`timescale 1ns/1ps

module tb_core;

  logic clk;
  logic rst_n;

  initial clk = 1'b0;

  core_top dut (
      .clk  (clk),
      .rst_n(rst_n)
  );

  always #5 clk <= ~clk;

  integer trace_fd;
  string  program_hex;
  int     max_cycles;
  int     cycle_count;

  initial begin
    if (!$value$plusargs("PROGRAM=%s", program_hex))
      program_hex = "tb/programs/sample_hazards.hex";
    if (!$value$plusargs("MAX_CYCLES=%d", max_cycles))
      max_cycles = 1000;

    $dumpfile("dump.vcd");
    $dumpvars(0, tb_core);

    $readmemh(program_hex, dut.if_stage_inst.imem_inst.mem);

    trace_fd = $fopen("retire_log.txt", "w");
    if (trace_fd == 0) begin
      $fatal(1, "ERROR: could not open retire_log.txt for writing");
    end

    cycle_count = 0;
    rst_n = 1'b0;
    repeat (2) @(posedge clk);
    rst_n = 1'b1;

    while (cycle_count < max_cycles) begin
      @(posedge clk);
      cycle_count++;
    end

    $fclose(trace_fd);
    $display("tb_core: reached MAX_CYCLES (%0d) on %s", max_cycles, program_hex);
    $finish;
  end

  logic [31:0] retire_pc;
  assign retire_pc = dut.memwb_pc4_q - 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      // Held in reset: no trace logging
    end else if (dut.memwb_valid_q) begin
      if (dut.memwb_ctrl_q.is_ebreak) begin
        $fclose(trace_fd);
        $display("tb_core: EBREAK retired at PC=0x%08h after %0d cycles (%s)",
                 retire_pc, cycle_count, program_hex);
        $finish;
      end else if (dut.memwb_ctrl_q.reg_write && (dut.memwb_rd_addr_q != 5'd0)) begin
        $fdisplay(trace_fd, "%08h R %0d %08h",
                  retire_pc, dut.memwb_rd_addr_q, dut.memwb_wb_data_q);
      end else if (dut.memwb_ctrl_q.mem_write) begin
        $fdisplay(trace_fd, "%08h M %08h %08h %0d",
                  retire_pc, dut.memwb_store_addr_q, dut.memwb_store_data_q,
                  dut.memwb_ctrl_q.mem_size);
      end
    end
  end

  // ============ Bonus: Functional Coverage (27 cover points) ============
  int cov_fwd_exmem_a, cov_fwd_exmem_b, cov_fwd_memwb_a, cov_fwd_memwb_b;
  int cov_fwd_priority, cov_load_use_stall, cov_wb_id_bypass;
  int cov_br_taken, cov_br_not_taken, cov_br_pred_hit;
  int cov_br_mispred_nt, cov_br_mispred_t, cov_jump_ex;
  int cov_trap_instr_mis, cov_trap_illegal, cov_trap_load_mis;
  int cov_trap_store_mis, cov_trap_ecall, cov_trap_beats_br, cov_shadow_squash;
  int cov_cache_hit, cov_cache_miss, cov_tlb_hit, cov_tlb_miss;
  int cov_cache_write, cov_mem_stall_cyc, cov_mem_stall_fwd_latch;

  logic ex_br_commit;
  assign ex_br_commit = dut.branch_in_ex && !dut.trap_mem && !dut.mem_stall;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cov_fwd_exmem_a         <= 0; cov_fwd_exmem_b    <= 0;
      cov_fwd_memwb_a         <= 0; cov_fwd_memwb_b    <= 0;
      cov_fwd_priority        <= 0; cov_load_use_stall <= 0;
      cov_wb_id_bypass        <= 0;
      cov_br_taken            <= 0; cov_br_not_taken   <= 0;
      cov_br_pred_hit         <= 0; cov_br_mispred_nt  <= 0;
      cov_br_mispred_t        <= 0; cov_jump_ex        <= 0;
      cov_trap_instr_mis      <= 0; cov_trap_illegal   <= 0;
      cov_trap_load_mis       <= 0; cov_trap_store_mis <= 0;
      cov_trap_ecall          <= 0; cov_trap_beats_br  <= 0;
      cov_shadow_squash       <= 0;
      cov_cache_hit           <= 0; cov_cache_miss     <= 0;
      cov_tlb_hit             <= 0; cov_tlb_miss       <= 0;
      cov_cache_write         <= 0; cov_mem_stall_cyc  <= 0;
      cov_mem_stall_fwd_latch <= 0;
    end else begin
      // Hazards (Phase 1)
      if (!dut.mem_stall && dut.fwd_a_sel == 2'b01) begin cov_fwd_exmem_a <= cov_fwd_exmem_a + 1; cover (1); end
      if (!dut.mem_stall && dut.fwd_b_sel == 2'b01) begin cov_fwd_exmem_b <= cov_fwd_exmem_b + 1; cover (1); end
      if (!dut.mem_stall && dut.fwd_a_sel == 2'b10) begin cov_fwd_memwb_a <= cov_fwd_memwb_a + 1; cover (1); end
      if (!dut.mem_stall && dut.fwd_b_sel == 2'b10) begin cov_fwd_memwb_b <= cov_fwd_memwb_b + 1; cover (1); end
      if (!dut.mem_stall &&
          dut.exmem_valid_q && dut.exmem_ctrl_q.reg_write && !dut.trap_mem &&
          dut.memwb_valid_q && dut.memwb_ctrl_q.reg_write &&
          (dut.exmem_rd_addr_q != 5'd0) && (dut.exmem_rd_addr_q == dut.memwb_rd_addr_q) &&
          ((dut.idex_rs1_addr_q == dut.exmem_rd_addr_q) ||
           (dut.idex_rs2_addr_q == dut.exmem_rd_addr_q))) begin
        cov_fwd_priority <= cov_fwd_priority + 1; cover (1);
      end
      if (dut.stall_if && dut.stall_id && dut.bubble_ex && !dut.mem_stall && !dut.trap_mem) begin
        cov_load_use_stall <= cov_load_use_stall + 1; cover (1);
      end
      if (dut.ifid_valid_q && dut.wb_rd_we && (dut.wb_rd_addr != 5'd0) &&
          ((dut.id_rs1_addr == dut.wb_rd_addr) || (dut.id_rs2_addr == dut.wb_rd_addr))) begin
        cov_wb_id_bypass <= cov_wb_id_bypass + 1; cover (1);
      end

      // Branches & Jumps (Phase 2)
      if (ex_br_commit &&  dut.jump_taken_ex) begin cov_br_taken     <= cov_br_taken + 1;     cover (1); end
      if (ex_br_commit && !dut.jump_taken_ex) begin cov_br_not_taken <= cov_br_not_taken + 1; cover (1); end
      if (ex_br_commit && !dut.redirect_ex)   begin cov_br_pred_hit  <= cov_br_pred_hit + 1;  cover (1); end
      if (ex_br_commit &&  dut.redirect_ex && !dut.idex_pred_taken_q) begin
        cov_br_mispred_nt <= cov_br_mispred_nt + 1; cover (1);
      end
      if (ex_br_commit &&  dut.redirect_ex &&  dut.idex_pred_taken_q) begin
        cov_br_mispred_t <= cov_br_mispred_t + 1; cover (1);
      end
      if (dut.idex_valid_q && dut.idex_ctrl_q.is_jump && !dut.trap_mem && !dut.mem_stall) begin
        cov_jump_ex <= cov_jump_ex + 1; cover (1);
      end

      // Exceptions & Corner Cases (Phase 2)
      if (dut.instr_misaligned_mem) begin cov_trap_instr_mis <= cov_trap_instr_mis + 1; cover (1); end
      if (dut.illegal_mem)          begin cov_trap_illegal   <= cov_trap_illegal + 1;   cover (1); end
      if (dut.load_misaligned_mem)  begin cov_trap_load_mis  <= cov_trap_load_mis + 1;  cover (1); end
      if (dut.store_misaligned_mem) begin cov_trap_store_mis <= cov_trap_store_mis + 1; cover (1); end
      if (dut.ecall_mem)            begin cov_trap_ecall     <= cov_trap_ecall + 1;     cover (1); end
      if (dut.trap_mem && dut.redirect_ex) begin cov_trap_beats_br <= cov_trap_beats_br + 1; cover (1); end
      if (dut.redirect_ex && !dut.mem_stall && !dut.trap_mem && dut.ifid_valid_q &&
          (dut.id_ctrl.illegal || dut.id_ctrl.is_ecall)) begin
        cov_shadow_squash <= cov_shadow_squash + 1; cover (1);
      end

      // Memory Hierarchy — Cache & TLB (Phase 3)
      if (int'(dut.mem_stage_inst.c_hits) > cov_cache_hit) begin
        cov_cache_hit <= int'(dut.mem_stage_inst.c_hits); cover (1);
      end
      if (int'(dut.mem_stage_inst.c_misses) > cov_cache_miss) begin
        cov_cache_miss <= int'(dut.mem_stage_inst.c_misses); cover (1);
      end
      if ((int'(dut.mem_stage_inst.tlb_access_count) - int'(dut.mem_stage_inst.tlb_miss_count)) > cov_tlb_hit) begin
        cov_tlb_hit <= int'(dut.mem_stage_inst.tlb_access_count) - int'(dut.mem_stage_inst.tlb_miss_count); cover (1);
      end
      if (int'(dut.mem_stage_inst.tlb_miss_count) > cov_tlb_miss) begin
        cov_tlb_miss <= int'(dut.mem_stage_inst.tlb_miss_count); cover (1);
      end
      if (dut.mem_stage_inst.dmem_inst.we) begin cov_cache_write   <= cov_cache_write + 1;   cover (1); end
      if (dut.mem_stall)                   begin cov_mem_stall_cyc <= cov_mem_stall_cyc + 1; cover (1); end
      if (dut.mem_stall && dut.idex_valid_q &&
          ((dut.fwd_a_sel == 2'b10) || (dut.fwd_b_sel == 2'b10))) begin
        cov_mem_stall_fwd_latch <= cov_mem_stall_fwd_latch + 1; cover (1);
      end
    end
  end

  final begin
    int c_hits, c_misses, t_hits, t_misses;
    c_hits   = int'(dut.mem_stage_inst.c_hits);
    c_misses = int'(dut.mem_stage_inst.c_misses);
    t_misses = int'(dut.mem_stage_inst.tlb_miss_count);
    t_hits   = int'(dut.mem_stage_inst.tlb_access_count) - t_misses;
    $display("COV_HAZ: exmem_a=%0d exmem_b=%0d memwb_a=%0d memwb_b=%0d prio=%0d lu_stall=%0d wb_id=%0d",
             cov_fwd_exmem_a, cov_fwd_exmem_b, cov_fwd_memwb_a, cov_fwd_memwb_b,
             cov_fwd_priority, cov_load_use_stall, cov_wb_id_bypass);
    $display("COV_BR : taken=%0d nt=%0d pred_hit=%0d misp_nt=%0d misp_t=%0d jump=%0d",
             cov_br_taken, cov_br_not_taken, cov_br_pred_hit,
             cov_br_mispred_nt, cov_br_mispred_t, cov_jump_ex);
    $display("COV_EXC: imis=%0d ill=%0d lmis=%0d smis=%0d ecall=%0d trap_gt_br=%0d shadow_sq=%0d",
             cov_trap_instr_mis, cov_trap_illegal, cov_trap_load_mis,
             cov_trap_store_mis, cov_trap_ecall, cov_trap_beats_br, cov_shadow_squash);
    $display("COV_MEM: c_hit=%0d c_miss=%0d c_wt=%0d t_hit=%0d t_miss=%0d stall_cyc=%0d stall_fwd=%0d",
             c_hits, c_misses, cov_cache_write, t_hits, t_misses,
             cov_mem_stall_cyc, cov_mem_stall_fwd_latch);
`ifdef VERILATOR
    $c("Verilated::threadContextp()->coveragep()->write(\"coverage.dat\");");
`endif
  end

endmodule : tb_core
