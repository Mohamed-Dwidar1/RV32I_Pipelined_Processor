// ============================================================
// core_top.sv — 5-stage in-order RV32I pipeline top level.
//
// Retirement is observed by tb/tb_core.sv via hierarchical
// references into the MEM/WB registers (memwb_*_q). Do not
// rename those signals without updating tb/tb_core.sv.
//
// Phase 3: mem_stall (from cache/TLB) freezes EX/MEM and
// bubbles MEM/WB in addition to the existing Phase 1 stalls.
// ============================================================
module core_top import rv32i_pkg::*; #(
    parameter logic [31:0] TRAP_VECTOR = 32'h0000_0100
) (
    input logic clk,
    input logic rst_n
);

  // ================= IF =================
  logic [31:0] if_pc, if_instr;
  logic        stall_if, stall_id, bubble_ex;
  logic        jump_taken_ex;
  logic [31:0] jump_target_ex;

  logic        pred_taken_if, redirect_ex;
  logic [31:0] pred_target_if, redirect_pc_ex;
  logic        trap_mem;
  logic        pc_redirect;
  logic [31:0] pc_redirect_target;
  logic        if_pc_misaligned;
  logic        ifid_pred_taken_q, idex_pred_taken_q;
  logic [31:0] ifid_pred_target_q, idex_pred_target_q;

  assign if_pc_misaligned   = (if_pc[1:0] != 2'b00);
  assign pc_redirect        = trap_mem || redirect_ex;
  assign pc_redirect_target = trap_mem ? TRAP_VECTOR : redirect_pc_ex;
  logic        mem_stall;

  // Combined stall: Phase 1 hazards OR Phase 3 memory stall
  logic stall_if_all, stall_id_all;
  assign stall_if_all = stall_if | mem_stall;
  assign stall_id_all = stall_id | mem_stall;

  if_stage if_stage_inst (

      .clk           (clk),
      .rst_n         (rst_n),
      .stall         (stall_if_all),
      .pc_sel_jump   (pc_redirect),
      .pc_jump_target(pc_redirect_target),
      .pred_taken    (pred_taken_if && !if_pc_misaligned),
      .pred_target   (pred_target_if),
      .pc_out        (if_pc),
      .instr_out     (if_instr) 
 );

  // ============== IF/ID register ==============
  logic        ifid_valid_q;
  logic [31:0] ifid_pc_q, ifid_instr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ifid_valid_q <= 1'b0;
      ifid_pc_q    <= 32'd0;
      ifid_instr_q <= 32'h0000_0013; // NOP
    end else if (trap_mem || redirect_ex) begin
      ifid_valid_q <= 1'b0;
      ifid_pc_q    <= 32'd0;
      ifid_instr_q <= 32'h0000_0013;
    end else if (!stall_id_all) begin
      ifid_valid_q <= 1'b1;
      ifid_pc_q    <= if_pc;
      ifid_instr_q <= if_pc_misaligned ? 32'h0000_0013 : if_instr;
    end
  end

  // ================= ID =================
  logic [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
  logic [31:0] id_rs1_data, id_rs2_data, id_imm;
  ctrl_t       id_ctrl;

  logic [4:0]  wb_rd_addr;
  logic [31:0] wb_rd_data;
  logic        wb_rd_we;

  id_stage id_stage_inst (
      .clk       (clk),
      .instr     (ifid_instr_q),
      .wb_rd_addr(wb_rd_addr),
      .wb_rd_data(wb_rd_data),
      .wb_rd_we  (wb_rd_we),
      .rs1_addr  (id_rs1_addr),
      .rs2_addr  (id_rs2_addr),
      .rd_addr   (id_rd_addr),
      .rs1_data  (id_rs1_data),
      .rs2_data  (id_rs2_data),
      .imm       (id_imm),
      .ctrl      (id_ctrl)
  );

  // ============== ID/EX register ==============
  logic        idex_valid_q;
  logic [31:0] idex_pc_q, idex_rs1_q, idex_rs2_q, idex_imm_q;
  logic [4:0]  idex_rs1_addr_q, idex_rs2_addr_q, idex_rd_addr_q;
  ctrl_t       idex_ctrl_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      idex_valid_q    <= 1'b0;
      idex_ctrl_q     <= '0;
      idex_pc_q       <= 32'd0;
      idex_rs1_q      <= 32'd0;
      idex_rs2_q      <= 32'd0;
      idex_imm_q      <= 32'd0;
      idex_rs1_addr_q <= 5'd0;
      idex_rs2_addr_q <= 5'd0;
      idex_rd_addr_q  <= 5'd0;
    end else if (trap_mem) begin
      idex_valid_q    <= 1'b0;
      idex_ctrl_q     <= '0;
      idex_pc_q       <= 32'd0;
      idex_rs1_q      <= 32'd0;
      idex_rs2_q      <= 32'd0;
      idex_imm_q      <= 32'd0;
      idex_rs1_addr_q <= 5'd0;
      idex_rs2_addr_q <= 5'd0;
      idex_rd_addr_q  <= 5'd0;
      end else if (mem_stall) begin
      // freeze, but latch the forwarded operands so a producer that
      // leaves WB during the stall is not lost
      idex_rs1_q <= ex_rs1_fwd;
      idex_rs2_q <= ex_rs2_fwd;
      end else if (redirect_ex || bubble_ex) begin
      idex_valid_q    <= 1'b0;
      idex_ctrl_q     <= '0;
      idex_pc_q       <= 32'd0;
      idex_rs1_q      <= 32'd0;
      idex_rs2_q      <= 32'd0;
      idex_imm_q      <= 32'd0;
      idex_rs1_addr_q <= 5'd0;
      idex_rs2_addr_q <= 5'd0;
      idex_rd_addr_q  <= 5'd0;
    end else begin
      idex_valid_q    <= ifid_valid_q;
      idex_ctrl_q     <= ifid_valid_q ? id_ctrl : '0;
      idex_pc_q       <= ifid_pc_q;
      idex_rs1_q      <= id_rs1_data;
      idex_rs2_q      <= id_rs2_data;
      idex_imm_q      <= id_imm;
      idex_rs1_addr_q <= id_rs1_addr;
      idex_rs2_addr_q <= id_rs2_addr;
      idex_rd_addr_q  <= id_rd_addr;
    end
  end

  // ================= EX =================
  logic [31:0] ex_alu_result, ex_store_data;
  logic [1:0]  fwd_a_sel, fwd_b_sel;
  logic [31:0] exmem_alu_result_q, exmem_pc4_q, exmem_fwd_data, memwb_wb_data_q;
  ctrl_t       exmem_ctrl_q;

  // Forward PC+4 for JAL/JALR, otherwise ALU result
  assign exmem_fwd_data = (exmem_ctrl_q.wb_sel == WB_PC4) ? exmem_pc4_q : exmem_alu_result_q;
  logic [31:0] ex_rs1_fwd, ex_rs2_fwd;
  ex_stage ex_stage_inst (
      .ctrl          (idex_ctrl_q),
      .pc            (idex_pc_q),
      .rs1_data      (idex_rs1_q),
      .rs2_data      (idex_rs2_q),
      .imm           (idex_imm_q),
      .fwd_a_sel     (fwd_a_sel),
      .fwd_b_sel     (fwd_b_sel),
      .fwd_exmem_data(exmem_fwd_data),
      .fwd_memwb_data(memwb_wb_data_q),
      .alu_result    (ex_alu_result),
      .store_data    (ex_store_data),
      .rs1_fwd_out   (ex_rs1_fwd),
      .rs2_fwd_out   (ex_rs2_fwd),
      .jump_target   (jump_target_ex),
      .jump_taken    (jump_taken_ex)
  );
  // ============== Branch prediction ==============
  logic [31:0] actual_next_pc, predicted_next_pc;
  logic        branch_in_ex;
  assign branch_in_ex      = idex_valid_q && idex_ctrl_q.is_branch;
  assign actual_next_pc    = jump_taken_ex ? jump_target_ex : idex_pc_q + 32'd4;
  assign predicted_next_pc = idex_pred_taken_q ? idex_pred_target_q : idex_pc_q + 32'd4;
  assign redirect_ex       = idex_valid_q && (idex_pc_q[1:0] == 2'b00) && (actual_next_pc != predicted_next_pc);
  assign redirect_pc_ex    = actual_next_pc;

  branch_predictor branch_predictor_inst (
      .clk          (clk),
      .rst_n        (rst_n),
      .fetch_pc     (if_pc),
      .pred_taken   (pred_taken_if),
      .pred_target  (pred_target_if),
      .update_en    (branch_in_ex && !trap_mem && !mem_stall),
      .update_pc    (idex_pc_q),
      .update_taken (jump_taken_ex),
      .update_target(jump_target_ex)
  );

  // The guess travels with its instruction
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else begin
      if (trap_mem || redirect_ex) begin
        ifid_pred_taken_q  <= 1'b0;
        ifid_pred_target_q <= 32'd0;
      end else if (!stall_id_all) begin
        ifid_pred_taken_q  <= pred_taken_if && !if_pc_misaligned;
        ifid_pred_target_q <= pred_target_if;
      end

      if (trap_mem) begin
        idex_pred_taken_q  <= 1'b0;
        idex_pred_target_q <= 32'd0;
      end else if (mem_stall) begin
        // hold
      end else if (redirect_ex || bubble_ex) begin
        idex_pred_taken_q  <= 1'b0;
        idex_pred_target_q <= 32'd0;
      end else begin
        idex_pred_taken_q  <= ifid_pred_taken_q;
        idex_pred_target_q <= ifid_pred_target_q;
      end
    end
  end
  // ============== EX/MEM register ==============
  logic        exmem_valid_q;
  logic [31:0] exmem_store_data_q;
  logic [4:0]  exmem_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      exmem_valid_q      <= 1'b0;
      exmem_ctrl_q       <= '0;
      exmem_alu_result_q <= 32'd0;
      exmem_store_data_q <= 32'd0;
      exmem_pc4_q        <= 32'd0;
      exmem_rd_addr_q    <= 5'd0;

    end else if (trap_mem) begin
      exmem_valid_q      <= 1'b0;
      exmem_ctrl_q       <= '0;
      exmem_alu_result_q <= 32'd0;
      exmem_store_data_q <= 32'd0;
      exmem_pc4_q        <= 32'd0;
      exmem_rd_addr_q    <= 5'd0;
    end else if (mem_stall) begin
      // freeze: the instruction stuck in MEM keeps its address/data stable
      // for the cache/TLB until the access finally completes
    end else begin

      exmem_valid_q      <= idex_valid_q;
      exmem_ctrl_q       <= idex_ctrl_q;
      exmem_alu_result_q <= ex_alu_result;
      exmem_store_data_q <= ex_store_data;
      exmem_pc4_q        <= idex_pc_q + 32'd4;
      exmem_rd_addr_q    <= idex_rd_addr_q;
    end
  end

  // ================= Exceptions (MEM stage) =================
  logic [31:0] exmem_pc;
  logic        instr_misaligned_mem, illegal_mem, ecall_mem;
  logic        addr_misaligned_mem, load_misaligned_mem, store_misaligned_mem;
  logic [31:0] mepc_q, mcause_q;

  assign exmem_pc = exmem_pc4_q - 32'd4;
  assign addr_misaligned_mem =
      ((exmem_ctrl_q.mem_size == 2'b01) && (exmem_alu_result_q[0] != 1'b0)) ||
      ((exmem_ctrl_q.mem_size == 2'b10) && (exmem_alu_result_q[1:0] != 2'b00));

  assign instr_misaligned_mem = exmem_valid_q && (exmem_pc[1:0] != 2'b00);
  assign illegal_mem          = exmem_valid_q && exmem_ctrl_q.illegal;
  assign load_misaligned_mem  = exmem_valid_q && exmem_ctrl_q.mem_read  && addr_misaligned_mem;
  assign store_misaligned_mem = exmem_valid_q && exmem_ctrl_q.mem_write && addr_misaligned_mem;
  assign ecall_mem            = exmem_valid_q && exmem_ctrl_q.is_ecall;
  assign trap_mem             = instr_misaligned_mem || illegal_mem || load_misaligned_mem || store_misaligned_mem || ecall_mem;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mepc_q   <= 32'd0;
      mcause_q <= 32'd0;
    end else if (trap_mem) begin
      mepc_q <= exmem_pc;
      if      (instr_misaligned_mem) mcause_q <= 32'd0;  // Instruction address misaligned
      else if (illegal_mem)          mcause_q <= 32'd2;  // Illegal instruction
      else if (load_misaligned_mem)  mcause_q <= 32'd4;  // Load address misaligned
      else if (store_misaligned_mem) mcause_q <= 32'd6;  // Store address misaligned
      else                           mcause_q <= 32'd11; // Environment call from M-mode
      $display("TRAP: pc=0x%08h cause=%0d next_pc=0x%08h",
               exmem_pc,
               instr_misaligned_mem ? 0 :
               illegal_mem          ? 2 :
               load_misaligned_mem  ? 4 :
               store_misaligned_mem ? 6 : 11,
               TRAP_VECTOR);
     end
      end

  // ================= MEM =================
  logic [31:0] mem_rdata;

  mem_stage mem_stage_inst (
      .clk       (clk),
      .valid     (exmem_valid_q && !trap_mem),
      .rst_n     (rst_n),
      .ctrl      (exmem_ctrl_q),
      .alu_result(exmem_alu_result_q),
      .store_data(exmem_store_data_q),
      .mem_rdata (mem_rdata),
      .mem_stall (mem_stall)
  );

  // ============== MEM/WB register ==============
  logic        memwb_valid_q;
  ctrl_t       memwb_ctrl_q;
  logic [31:0] memwb_alu_result_q, memwb_mem_rdata_q, memwb_pc4_q;
  logic [31:0] memwb_store_addr_q, memwb_store_data_q;
  logic [4:0]  memwb_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      memwb_valid_q       <= 1'b0;
      memwb_ctrl_q        <= '0;
      memwb_alu_result_q  <= 32'd0;
      memwb_mem_rdata_q   <= 32'd0;
      memwb_pc4_q         <= 32'd0;
      memwb_rd_addr_q     <= 5'd0;
      memwb_store_addr_q  <= 32'd0;
      memwb_store_data_q  <= 32'd0;
    end else if (trap_mem) begin
      memwb_valid_q       <= 1'b0;
      memwb_ctrl_q        <= '0;
      memwb_alu_result_q  <= 32'd0;
      memwb_mem_rdata_q   <= 32'd0;
      memwb_pc4_q         <= 32'd0;
      memwb_rd_addr_q     <= 5'd0;
      memwb_store_addr_q  <= 32'd0;
      memwb_store_data_q  <= 32'd0;
    end else if (mem_stall) begin
      memwb_valid_q <= 1'b0;   // bubble: don't let WB write stale/garbage data
      memwb_ctrl_q  <= '0;
    end else begin

      memwb_valid_q       <= exmem_valid_q;
      memwb_ctrl_q        <= exmem_ctrl_q;
      memwb_alu_result_q  <= exmem_alu_result_q;
      memwb_mem_rdata_q   <= mem_rdata;
      memwb_pc4_q         <= exmem_pc4_q;
      memwb_rd_addr_q     <= exmem_rd_addr_q;
      memwb_store_addr_q  <= exmem_alu_result_q;
      memwb_store_data_q  <= exmem_store_data_q;
    end
  end

  // ================= WB =================
  wb_stage wb_stage_inst (
      .ctrl      (memwb_ctrl_q),
      .alu_result(memwb_alu_result_q),
      .mem_rdata (memwb_mem_rdata_q),
      .pc_plus4  (memwb_pc4_q),
      .wb_data   (memwb_wb_data_q)
  );

  assign wb_rd_addr = memwb_rd_addr_q;
  assign wb_rd_data = memwb_wb_data_q;
  assign wb_rd_we   = memwb_valid_q && memwb_ctrl_q.reg_write;

  // ================= Hazard Unit =================
  hazard_unit hazard_unit_inst (
      .id_rs1_addr    (id_rs1_addr),
      .id_rs2_addr    (id_rs2_addr),
      .idex_rs1_addr  (idex_rs1_addr_q),
      .idex_rs2_addr  (idex_rs2_addr_q),
      .idex_rd_addr   (idex_rd_addr_q),
      .idex_mem_read  (idex_valid_q && idex_ctrl_q.mem_read),
      .exmem_rd_addr  (exmem_rd_addr_q),
      .exmem_reg_write(exmem_valid_q && exmem_ctrl_q.reg_write && !trap_mem),
      .memwb_rd_addr  (memwb_rd_addr_q),
      .memwb_reg_write(memwb_valid_q && memwb_ctrl_q.reg_write),
      .fwd_a_sel      (fwd_a_sel),
      .fwd_b_sel      (fwd_b_sel),
      .stall_if       (stall_if),
      .stall_id       (stall_id),
      .bubble_ex      (bubble_ex)
  );
  // ============ Counters for the report ============
  int cycles, retired, branches, mispredicts, traps;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cycles <= 0; retired <= 0; branches <= 0; mispredicts <= 0; traps <= 0;
    end else begin
      cycles <= cycles + 1;
      if (memwb_valid_q)                            retired     <= retired + 1;
      if (branch_in_ex && !trap_mem && !mem_stall)                branches    <= branches + 1;
      if (branch_in_ex && redirect_ex && !trap_mem && !mem_stall) mispredicts <= mispredicts + 1;
      if (trap_mem)                                 traps       <= traps + 1;
    end
  end

  final begin
    $display("STATS: cycles=%0d instructions=%0d CPI=%.3f branches=%0d mispredicts=%0d traps=%0d",
             cycles, retired, (retired > 0) ? (real'(cycles) / real'(retired)) : 0.0,
             branches, mispredicts, traps);
  end

`ifndef SYNTHESIS
  // ============ Bonus: Pipeline Invariant Assertions ============
  // Monotonic sequence ID assigned per fetched instruction to prove
  // strict in-order retirement with zero double-retirements.
  longint unsigned next_seq_q, ifid_seq_q, idex_seq_q, exmem_seq_q, memwb_seq_q;
  longint unsigned last_retire_seq_q;
  logic            prev_trap_mem_q, prev_mem_stall_q, prev_redirect_ex_q;
  logic [31:0]     prev_redirect_pc_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      next_seq_q         <= 64'd1;
      ifid_seq_q         <= 64'd0;
      idex_seq_q         <= 64'd0;
      exmem_seq_q        <= 64'd0;
      memwb_seq_q        <= 64'd0;
      last_retire_seq_q  <= 64'd0;
      prev_trap_mem_q    <= 1'b0;
      prev_mem_stall_q   <= 1'b0;
      prev_redirect_ex_q <= 1'b0;
      prev_redirect_pc_q <= 32'd0;
    end else begin
      prev_trap_mem_q    <= trap_mem;
      prev_mem_stall_q   <= mem_stall;
      prev_redirect_ex_q <= redirect_ex;
      prev_redirect_pc_q <= redirect_pc_ex;

      if (trap_mem || redirect_ex) begin
        ifid_seq_q <= 64'd0;
      end else if (!stall_id_all) begin
        ifid_seq_q <= next_seq_q;
        next_seq_q <= next_seq_q + 64'd1;
      end

      if (trap_mem)                         idex_seq_q <= 64'd0;
      else if (mem_stall)                   idex_seq_q <= idex_seq_q;
      else if (redirect_ex || bubble_ex)    idex_seq_q <= 64'd0;
      else                                  idex_seq_q <= ifid_valid_q ? ifid_seq_q : 64'd0;

      if (trap_mem)                         exmem_seq_q <= 64'd0;
      else if (mem_stall)                   exmem_seq_q <= exmem_seq_q;
      else                                  exmem_seq_q <= idex_valid_q ? idex_seq_q : 64'd0;

      if (trap_mem || mem_stall)            memwb_seq_q <= 64'd0;
      else                                  memwb_seq_q <= exmem_valid_q ? exmem_seq_q : 64'd0;

      if (memwb_valid_q)                    last_retire_seq_q <= memwb_seq_q;

      // A1: Strictly in-order retirement & no double-retirement of any instruction
      if (memwb_valid_q) begin
        assert (memwb_seq_q > last_retire_seq_q)
          else $error("ASSERT A1 FAIL: duplicate/out-of-order retire seq=%0d prev=%0d",
                      memwb_seq_q, last_retire_seq_q);
      end

      // A2: Memory stall always inserts a bubble into MEM/WB (no duplicate commit)
      if (prev_mem_stall_q) begin
        assert (!memwb_valid_q)
          else $error("ASSERT A2 FAIL: memwb_valid_q asserted immediately after mem_stall");
      end

      // A3: No forwarding from squashed, non-writing, trapping, or x0 EX/MEM slots
      if (fwd_a_sel == 2'b01) begin
        assert (exmem_valid_q && exmem_ctrl_q.reg_write && !trap_mem && (exmem_rd_addr_q != 5'd0))
          else $error("ASSERT A3a FAIL: invalid EX/MEM forwarding on rs1");
      end
      if (fwd_b_sel == 2'b01) begin
        assert (exmem_valid_q && exmem_ctrl_q.reg_write && !trap_mem && (exmem_rd_addr_q != 5'd0))
          else $error("ASSERT A3b FAIL: invalid EX/MEM forwarding on rs2");
      end

      // A4: No forwarding from squashed, non-writing, or x0 MEM/WB slots, and never into x0
      if (fwd_a_sel == 2'b10) begin
        assert (memwb_valid_q && memwb_ctrl_q.reg_write && (memwb_rd_addr_q != 5'd0))
          else $error("ASSERT A4a FAIL: invalid MEM/WB forwarding on rs1");
      end
      if (fwd_b_sel == 2'b10) begin
        assert (memwb_valid_q && memwb_ctrl_q.reg_write && (memwb_rd_addr_q != 5'd0))
          else $error("ASSERT A4b FAIL: invalid MEM/WB forwarding on rs2");
      end
      assert (!((fwd_a_sel != 2'b00) && (idex_rs1_addr_q == 5'd0)))
        else $error("ASSERT A4c FAIL: forwarded into x0 (rs1)");
      assert (!((fwd_b_sel != 2'b00) && (idex_rs2_addr_q == 5'd0)))
        else $error("ASSERT A4d FAIL: forwarded into x0 (rs2)");

      // A5: Register x0 always reads as zero
      if (id_rs1_addr == 5'd0) begin
        assert (id_rs1_data == 32'd0)
          else $error("ASSERT A5a FAIL: x0 read non-zero on rs1 (0x%08h)", id_rs1_data);
      end
      if (id_rs2_addr == 5'd0) begin
        assert (id_rs2_data == 32'd0)
          else $error("ASSERT A5b FAIL: x0 read non-zero on rs2 (0x%08h)", id_rs2_data);
      end

      // A6: Bounded 1-cycle trap redirect to TRAP_VECTOR with full pipeline flush
      if (prev_trap_mem_q) begin
        assert (if_pc == TRAP_VECTOR)
          else $error("ASSERT A6a FAIL: PC=0x%08h != TRAP_VECTOR after trap", if_pc);
        assert (!ifid_valid_q && !idex_valid_q && !exmem_valid_q && !memwb_valid_q)
          else $error("ASSERT A6b FAIL: pipeline not fully flushed after trap");
      end

      // A7: Trapping instruction never writes dmem and never asserts mem_stall
      if (trap_mem) begin
        assert (!mem_stage_inst.dmem_inst.we)
          else $error("ASSERT A7a FAIL: dmem write asserted during trap");
        assert (!mem_stall)
          else $error("ASSERT A7b FAIL: mem_stall asserted during trap");
      end

      // A8: Branch predictor updates only on valid, un-trapped, un-stalled branches;
      //     un-stalled EX redirect flushes IF/ID and ID/EX and lands on target next cycle
      assert (!(branch_predictor_inst.update_en &&
                (trap_mem || mem_stall || !idex_valid_q || !idex_ctrl_q.is_branch)))
        else $error("ASSERT A8a FAIL: spurious branch_predictor update");
      if (prev_redirect_ex_q && !prev_mem_stall_q && !prev_trap_mem_q) begin
        assert (!ifid_valid_q && !idex_valid_q && (if_pc == prev_redirect_pc_q))
          else $error("ASSERT A8b FAIL: bad redirect recovery PC=0x%08h exp=0x%08h",
                      if_pc, prev_redirect_pc_q);
      end

      // A9: Load-use hazard never leaks un-bubbled into EX while load is in MEM
      if (exmem_valid_q && exmem_ctrl_q.mem_read && (exmem_rd_addr_q != 5'd0) && idex_valid_q) begin
        assert ((idex_rs1_addr_q != exmem_rd_addr_q) && (idex_rs2_addr_q != exmem_rd_addr_q))
          else $error("ASSERT A9 FAIL: unresolved load-use hazard on x%0d", exmem_rd_addr_q);
      end

      // A10: Forwarding priority — EX/MEM always overrides MEM/WB when both match
      if (idex_valid_q && exmem_valid_q && exmem_ctrl_q.reg_write && !trap_mem &&
          (exmem_rd_addr_q != 5'd0)) begin
        if (idex_rs1_addr_q == exmem_rd_addr_q) begin
          assert (fwd_a_sel == 2'b01)
            else $error("ASSERT A10a FAIL: EX/MEM did not take forwarding priority on rs1 (fwd_a_sel=%b)",
                        fwd_a_sel);
        end
        if (idex_rs2_addr_q == exmem_rd_addr_q) begin
          assert (fwd_b_sel == 2'b01)
            else $error("ASSERT A10b FAIL: EX/MEM did not take forwarding priority on rs2 (fwd_b_sel=%b)",
                        fwd_b_sel);
        end
      end
    end
  end
`endif

endmodule : core_top

