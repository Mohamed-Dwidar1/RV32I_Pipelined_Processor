// ============================================================
// ex_stage.sv — ALU, forwarding muxes, and JAL/JALR target
// resolution.
//
// fwd_a_sel / fwd_b_sel encodings (from hazard_unit.sv):
//   2'b00 = no forwarding (use ID/EX register value)
//   2'b01 = forward from EX/MEM stage
//   2'b10 = forward from MEM/WB stage
// ============================================================
module ex_stage import rv32i_pkg::*; (
    input  ctrl_t       ctrl,
    input  logic [31:0] pc,
    input  logic [31:0] rs1_data,
    input  logic [31:0] rs2_data,
    input  logic [31:0] imm,
    input  logic [1:0]  fwd_a_sel,
    input  logic [1:0]  fwd_b_sel,
    input  logic [31:0] fwd_exmem_data,
    input  logic [31:0] fwd_memwb_data,
    output logic [31:0] alu_result,
    output logic [31:0] store_data,
    output logic [31:0] rs1_fwd_out,
    output logic [31:0] rs2_fwd_out,
    output logic [31:0] jump_target,
    output logic        jump_taken
);

  logic [31:0] rs1_fwd, rs2_fwd;
  logic [31:0] op_a, op_b;

  always_comb begin
    unique case (fwd_a_sel)
      2'b01:   rs1_fwd = fwd_exmem_data;
      2'b10:   rs1_fwd = fwd_memwb_data;
      default: rs1_fwd = rs1_data;
    endcase
    unique case (fwd_b_sel)
      2'b01:   rs2_fwd = fwd_exmem_data;
      2'b10:   rs2_fwd = fwd_memwb_data;
      default: rs2_fwd = rs2_data;
    endcase
  end

  assign store_data = rs2_fwd;
  assign rs1_fwd_out = rs1_fwd;
  assign rs2_fwd_out = rs2_fwd;

  always_comb begin
    op_a = (ctrl.opa_sel == OP_A_PC)  ? pc  : rs1_fwd;
    op_b = (ctrl.opb_sel == OP_B_IMM) ? imm : rs2_fwd;
  end

  alu alu_inst (
      .op    (ctrl.alu_op),
      .a     (op_a),
      .b     (op_b),
      .result(alu_result)
  );

  

  // Compare the two numbers for a branch
  logic condition;
  always_comb begin
    case (ctrl.branch_funct3)
      3'b000:  condition = (rs1_fwd == rs2_fwd);                   // BEQ
      3'b001:  condition = (rs1_fwd != rs2_fwd);                   // BNE
      3'b100:  condition = ($signed(rs1_fwd) <  $signed(rs2_fwd)); // BLT
      3'b101:  condition = ($signed(rs1_fwd) >= $signed(rs2_fwd)); // BGE
      3'b110:  condition = (rs1_fwd <  rs2_fwd);                   // BLTU
      3'b111:  condition = (rs1_fwd >= rs2_fwd);                   // BGEU
      default: condition = 1'b0;
    endcase
  end

  // Jump for JAL/JALR, or for a branch whose condition is true
  always_comb begin
    jump_taken = ctrl.is_jump || (ctrl.is_branch && condition);
    if (!ctrl.is_branch && ctrl.opa_sel == OP_A_RS1)
      jump_target = (rs1_fwd + imm) & ~32'd1; // JALR
    else
      jump_target = pc + imm;                 // JAL and branches
  end
endmodule : ex_stage
