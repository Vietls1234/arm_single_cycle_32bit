`timescale 1ns/1ps
// Single-cycle ARM processor — educational implementation
// Based on the architecture described in Chapter 7, Section 7.6
// of Digital Design and Computer Architecture, ARM Edition.
// Supported subset: ADD, SUB, AND, ORR, LDR, STR, B.

module arm(
    input  logic        clk,
    input  logic        reset,
    output logic [31:0] PC,
    input  logic [31:0] Instr,
    output logic        MemWrite,
    output logic [31:0] ALUResult,
    output logic [31:0] WriteData,
    input  logic [31:0] ReadData
);
    logic [3:0] ALUFlags;
    logic       RegWrite, ALUSrc, MemtoReg, PCSrc;
    logic [1:0] RegSrc, ImmSrc, ALUControl;

    controller ctrl (
        .clk(clk), .reset(reset),
        .Instr(Instr[31:12]),
        .ALUFlags(ALUFlags),
        .RegSrc(RegSrc),
        .RegWrite(RegWrite),
        .ImmSrc(ImmSrc),
        .ALUSrc(ALUSrc),
        .ALUControl(ALUControl),
        .MemWrite(MemWrite),
        .MemtoReg(MemtoReg),
        .PCSrc(PCSrc)
    );

    datapath dp (
        .clk(clk), .reset(reset),
        .RegSrc(RegSrc),
        .RegWrite(RegWrite),
        .ImmSrc(ImmSrc),
        .ALUSrc(ALUSrc),
        .ALUControl(ALUControl),
        .MemtoReg(MemtoReg),
        .PCSrc(PCSrc),
        .ALUFlags(ALUFlags),
        .PC(PC),
        .Instr(Instr),
        .ALUResult(ALUResult),
        .WriteData(WriteData),
        .ReadData(ReadData)
    );
endmodule

module controller(
    input  logic         clk,
    input  logic         reset,
    input  logic [31:12] Instr,
    input  logic [3:0]   ALUFlags,
    output logic [1:0]   RegSrc,
    output logic         RegWrite,
    output logic [1:0]   ImmSrc,
    output logic         ALUSrc,
    output logic [1:0]   ALUControl,
    output logic         MemWrite,
    output logic         MemtoReg,
    output logic         PCSrc
);
    logic [1:0] FlagW;
    logic PCS, RegW, MemW;

    decoder dec (
        .Op(Instr[27:26]),
        .Funct(Instr[25:20]),
        .Rd(Instr[15:12]),
        .FlagW(FlagW),
        .PCS(PCS),
        .RegW(RegW),
        .MemW(MemW),
        .MemtoReg(MemtoReg),
        .ALUSrc(ALUSrc),
        .ImmSrc(ImmSrc),
        .RegSrc(RegSrc),
        .ALUControl(ALUControl)
    );

    condlogic cl (
        .clk(clk), .reset(reset),
        .Cond(Instr[31:28]),
        .ALUFlags(ALUFlags),
        .FlagW(FlagW),
        .PCS(PCS),
        .RegW(RegW),
        .MemW(MemW),
        .PCSrc(PCSrc),
        .RegWrite(RegWrite),
        .MemWrite(MemWrite)
    );
endmodule

module decoder(
    input  logic [1:0] Op,
    input  logic [5:0] Funct,
    input  logic [3:0] Rd,
    output logic [1:0] FlagW,
    output logic       PCS,
    output logic       RegW,
    output logic       MemW,
    output logic       MemtoReg,
    output logic       ALUSrc,
    output logic [1:0] ImmSrc,
    output logic [1:0] RegSrc,
    output logic [1:0] ALUControl
);
    logic [9:0] controls;
    logic Branch, ALUOp;

    always_comb begin
        controls = 10'bx;
        unique case (Op)
            2'b00: begin
                if (Funct[5])
                    controls = 10'b0000101001; // DP immediate
                else
                    controls = 10'b0000001001; // DP register
            end
            2'b01: begin
                if (Funct[0])
                    controls = 10'b0001111000; // LDR
                else
                    controls = 10'b1001110100; // STR
            end
            2'b10: begin
                controls = 10'b0110100010;     // B
            end
            default: controls = 10'bx;
        endcase

        {RegSrc, ImmSrc, ALUSrc, MemtoReg,
         RegW, MemW, Branch, ALUOp} = controls;
    end

    always_comb begin
        ALUControl = 2'b00;
        FlagW      = 2'b00;

        if (ALUOp) begin
            case (Funct[4:1])
                4'b0100: ALUControl = 2'b00; // ADD
                4'b0010: ALUControl = 2'b01; // SUB
                4'b0000: ALUControl = 2'b10; // AND
                4'b1100: ALUControl = 2'b11; // ORR
                default: ALUControl = 2'bxx;
            endcase

            FlagW[1] = Funct[0];
            FlagW[0] = Funct[0] &&
                       ((ALUControl == 2'b00) || (ALUControl == 2'b01));
        end
    end

    assign PCS = ((Rd == 4'b1111) && RegW) || Branch;
endmodule

module condlogic(
    input  logic       clk,
    input  logic       reset,
    input  logic [3:0] Cond,
    input  logic [3:0] ALUFlags,
    input  logic [1:0] FlagW,
    input  logic       PCS,
    input  logic       RegW,
    input  logic       MemW,
    output logic       PCSrc,
    output logic       RegWrite,
    output logic       MemWrite
);
    logic [1:0] FlagWrite;
    logic [3:0] Flags;
    logic CondEx;

    flopenr #(2) flagreg_hi (
        .clk(clk), .reset(reset), .en(FlagWrite[1]),
        .d(ALUFlags[3:2]), .q(Flags[3:2])
    );

    flopenr #(2) flagreg_lo (
        .clk(clk), .reset(reset), .en(FlagWrite[0]),
        .d(ALUFlags[1:0]), .q(Flags[1:0])
    );

    condcheck cc (
        .Cond(Cond), .Flags(Flags), .CondEx(CondEx)
    );

    assign FlagWrite = FlagW & {2{CondEx}};
    assign RegWrite  = RegW & CondEx;
    assign MemWrite  = MemW & CondEx;
    assign PCSrc     = PCS & CondEx;
endmodule

module condcheck(
    input  logic [3:0] Cond,
    input  logic [3:0] Flags,
    output logic       CondEx
);
    logic neg, zero, carry, overflow, ge;

    assign {neg, zero, carry, overflow} = Flags;
    assign ge = (neg == overflow);

    always_comb begin
        case (Cond)
            4'b0000: CondEx = zero;                  // EQ
            4'b0001: CondEx = ~zero;                 // NE
            4'b0010: CondEx = carry;                 // CS
            4'b0011: CondEx = ~carry;                // CC
            4'b0100: CondEx = neg;                   // MI
            4'b0101: CondEx = ~neg;                  // PL
            4'b0110: CondEx = overflow;              // VS
            4'b0111: CondEx = ~overflow;             // VC
            4'b1000: CondEx = carry & ~zero;         // HI
            4'b1001: CondEx = ~(carry & ~zero);      // LS
            4'b1010: CondEx = ge;                    // GE
            4'b1011: CondEx = ~ge;                   // LT
            4'b1100: CondEx = ~zero & ge;            // GT
            4'b1101: CondEx = ~(~zero & ge);         // LE
            4'b1110: CondEx = 1'b1;                  // AL
            default: CondEx = 1'bx;
        endcase
    end
endmodule

module datapath(
    input  logic        clk,
    input  logic        reset,
    input  logic [1:0]  RegSrc,
    input  logic        RegWrite,
    input  logic [1:0]  ImmSrc,
    input  logic        ALUSrc,
    input  logic [1:0]  ALUControl,
    input  logic        MemtoReg,
    input  logic        PCSrc,
    output logic [3:0]  ALUFlags,
    output logic [31:0] PC,
    input  logic [31:0] Instr,
    output logic [31:0] ALUResult,
    output logic [31:0] WriteData,
    input  logic [31:0] ReadData
);
    logic [31:0] PCNext, PCPlus4, PCPlus8;
    logic [31:0] ExtImm, SrcA, SrcB, Result;
    logic [3:0]  RA1, RA2;

    mux2 #(32) pc_mux (
        .d0(PCPlus4), .d1(Result), .s(PCSrc), .y(PCNext)
    );

    flopr #(32) pc_reg (
        .clk(clk), .reset(reset), .d(PCNext), .q(PC)
    );

    adder #(32) pc_add4 (
        .a(PC), .b(32'd4), .y(PCPlus4)
    );

    adder #(32) pc_add8 (
        .a(PCPlus4), .b(32'd4), .y(PCPlus8)
    );

    mux2 #(4) ra1_mux (
        .d0(Instr[19:16]), .d1(4'hF), .s(RegSrc[0]), .y(RA1)
    );

    mux2 #(4) ra2_mux (
        .d0(Instr[3:0]), .d1(Instr[15:12]), .s(RegSrc[1]), .y(RA2)
    );

    regfile rf (
        .clk(clk),
        .we3(RegWrite),
        .ra1(RA1),
        .ra2(RA2),
        .wa3(Instr[15:12]),
        .wd3(Result),
        .r15(PCPlus8),
        .rd1(SrcA),
        .rd2(WriteData)
    );

    mux2 #(32) result_mux (
        .d0(ALUResult), .d1(ReadData), .s(MemtoReg), .y(Result)
    );

    extend ext (
        .Instr(Instr[23:0]),
        .ImmSrc(ImmSrc),
        .ExtImm(ExtImm)
    );

    mux2 #(32) srcb_mux (
        .d0(WriteData), .d1(ExtImm), .s(ALUSrc), .y(SrcB)
    );

    alu u_alu (
        .a(SrcA),
        .b(SrcB),
        .ALUControl(ALUControl),
        .Result(ALUResult),
        .ALUFlags(ALUFlags)
    );
endmodule

module alu(
    input  logic [31:0] a,
    input  logic [31:0] b,
    input  logic [1:0]  ALUControl,
    output logic [31:0] Result,
    output logic [3:0]  ALUFlags
);
    logic carry;
    logic overflow;
    logic [32:0] tmp;

    always_comb begin
        Result   = 32'b0;
        carry    = 1'b0;
        overflow = 1'b0;
        tmp      = 33'b0;

        case (ALUControl)
            2'b00: begin
                tmp      = {1'b0, a} + {1'b0, b};
                Result   = tmp[31:0];
                carry    = tmp[32];
                overflow = (~(a[31] ^ b[31])) & (Result[31] ^ a[31]);
            end
            2'b01: begin
                tmp      = {1'b0, a} + {1'b0, ~b} + 33'd1;
                Result   = tmp[31:0];
                carry    = tmp[32];
                overflow = (a[31] ^ b[31]) & (Result[31] ^ a[31]);
            end
            2'b10: Result = a & b;
            2'b11: Result = a | b;
        endcase
    end

    assign ALUFlags = {Result[31], (Result == 32'b0), carry, overflow};
endmodule

module regfile(
    input  logic        clk,
    input  logic        we3,
    input  logic [3:0]  ra1, ra2, wa3,
    input  logic [31:0] wd3, r15,
    output logic [31:0] rd1, rd2
);
    logic [31:0] rf [0:14];

    always_ff @(posedge clk) begin
        if (we3 && (wa3 != 4'hF))
            rf[wa3] <= wd3;
    end

    assign rd1 = (ra1 == 4'hF) ? r15 : rf[ra1];
    assign rd2 = (ra2 == 4'hF) ? r15 : rf[ra2];
endmodule

module extend(
    input  logic [23:0] Instr,
    input  logic [1:0]  ImmSrc,
    output logic [31:0] ExtImm
);
    always_comb begin
        case (ImmSrc)
            2'b00:   ExtImm = {24'b0, Instr[7:0]};
            2'b01:   ExtImm = {20'b0, Instr[11:0]};
            2'b10:   ExtImm = {{6{Instr[23]}}, Instr[23:0], 2'b00};
            default: ExtImm = 32'bx;
        endcase
    end
endmodule

module adder #(parameter WIDTH = 8)(
    input  logic [WIDTH-1:0] a, b,
    output logic [WIDTH-1:0] y
);
    assign y = a + b;
endmodule

module flopr #(parameter WIDTH = 8)(
    input  logic             clk, reset,
    input  logic [WIDTH-1:0] d,
    output logic [WIDTH-1:0] q
);
    always_ff @(posedge clk, posedge reset) begin
        if (reset)
            q <= '0;
        else
            q <= d;
    end
endmodule

module flopenr #(parameter WIDTH = 8)(
    input  logic             clk, reset, en,
    input  logic [WIDTH-1:0] d,
    output logic [WIDTH-1:0] q
);
    always_ff @(posedge clk, posedge reset) begin
        if (reset)
            q <= '0;
        else if (en)
            q <= d;
    end
endmodule

module mux2 #(parameter WIDTH = 8)(
    input  logic [WIDTH-1:0] d0, d1,
    input  logic             s,
    output logic [WIDTH-1:0] y
);
    assign y = s ? d1 : d0;
endmodule