`timescale 1ns/1ps

// ============================================================================
// 1. TRANSACTION: Gói dữ liệu quan sát tại mỗi chu kỳ thực thi
// ============================================================================
class arm_transaction;
    bit [31:0] pc;
    bit [31:0] instr;
    bit        reg_write;
    bit [3:0]  rd;
    bit [31:0] reg_data;
    bit [31:0] alu_result;
    bit [3:0]  alu_flags;
    bit        mem_write;
    bit [31:0] mem_addr;
    bit [31:0] mem_wdata;
    bit [31:0] mem_rdata;
    bit        pc_src;
    bit        cond_ex;

    // Trạng thái nội bộ của DUT sau cạnh lên clock
    bit [31:0] dut_regs [0:15];
    bit [3:0]  dut_flags;
    bit [31:0] dut_mem_word;

    function string get_mnemonic();
        bit [1:0] op    = instr[27:26];
        bit [5:0] funct = instr[25:20];
        case (op)
            2'b00: begin
                case (funct[4:1])
                    4'b0100: return funct[0] ? "ADDS" : "ADD";
                    4'b0010: return funct[0] ? "SUBS" : "SUB";
                    4'b0000: return funct[0] ? "ANDS" : "AND";
                    4'b1100: return funct[0] ? "ORRS" : "OR";
                    default: return "DP_UNK";
                endcase
            end
            2'b01:   return funct[0] ? "LD" : "ST";
            2'b10:   return (instr[31:28] == 4'b0000) ? "BEQ" : "B";
            default: return "UNKNOWN";
        endcase
    endfunction
endclass

// ============================================================================
// 2. REFERENCE MODEL: Mô hình vàng độc lập cho PC, RegFile, DMEM và Flags
// ============================================================================
class arm_ref_model;
    bit [31:0] regs [0:15]; // R0..R14 + R15 (PC)
    bit [31:0] dmem [0:63]; // 64-word Data Memory
    bit        N, Z, C, V;

    function new();
        hard_reset();
    endfunction

  // Xóa toàn bộ hệ thống (dùng khi khởi tạo test case mới)
function void hard_reset();
    for (int i = 0; i < 16; i++) regs[i] = 32'h0000_0000;
    for (int i = 0; i < 64; i++) dmem[i] = 32'h0000_0000;
    {N, Z, C, V} = 4'b0000;
endfunction

// Mô phỏng đúng chân reset của CPU (chỉ đưa PC và Flags về 0)
function void cpu_reset();
    regs[15]     = 32'h0000_0000;
    {N, Z, C, V} = 4'b0000;
endfunction

    function bit check_cond(bit [3:0] cond);
        bit ge = (N == V);
        case (cond)
            4'b0000: return Z;             // EQ
            4'b0001: return ~Z;            // NE
            4'b0010: return C;             // CS
            4'b0011: return ~C;            // CC
            4'b0100: return N;             // MI
            4'b0101: return ~N;            // PL
            4'b0110: return V;             // VS
            4'b0111: return ~V;            // VC
            4'b1000: return C & ~Z;        // HI
            4'b1001: return ~(C & ~Z);     // LS
            4'b1010: return ge;            // GE
            4'b1011: return ~ge;           // LT
            4'b1100: return ~Z & ge;       // GT
            4'b1101: return ~(~Z & ge);    // LE
            4'b1110: return 1'b1;          // AL
            default: return 1'b0;
        endcase
    endfunction

    function void step(bit [31:0] instr);
        bit [3:0]  cond    = instr[31:28];
        bit [1:0]  op      = instr[27:26];
        bit [5:0]  funct   = instr[25:20];
        bit [3:0]  rn      = instr[19:16];
        bit [3:0]  rd      = instr[15:12];
        bit [3:0]  rm      = instr[3:0];
        bit [31:0] pc_cur  = regs[15];
        bit [31:0] pc_p4   = pc_cur + 32'd4;
        bit [31:0] pc_p8   = pc_cur + 32'd8;
        bit        cond_ex = check_cond(cond);

        bit [31:0] src_a, src_b, res, addr;
        bit [32:0] sum33;
        bit        next_pc_taken = 0;

        if (cond_ex) begin
            case (op)
                // Data Processing: ADD, SUB, AND, OR
                2'b00: begin
                    src_a = (rn == 4'd15) ? pc_p8 : regs[rn];
                    src_b = funct[5] ? {24'b0, instr[7:0]} :
                                       ((rm == 4'd15) ? pc_p8 : regs[rm]);
                    case (funct[4:1])
                        4'b0100: begin // ADD
                            sum33 = {1'b0, src_a} + {1'b0, src_b};
                            res   = sum33[31:0];
                            if (funct[0]) begin
                                N = res[31];
                                Z = (res == 32'b0);
                                C = sum33[32];
                                V = ~(src_a[31] ^ src_b[31]) & (src_a[31] ^ res[31]);
                            end
                        end
                        4'b0010: begin // SUB
                            sum33 = {1'b0, src_a} + {1'b0, ~src_b} + 33'd1;
                            res   = sum33[31:0];
                            if (funct[0]) begin
                                N = res[31];
                                Z = (res == 32'b0);
                                C = sum33[32];
                                V = (src_a[31] ^ src_b[31]) & (res[31] ^ src_a[31]);
                            end
                        end
                        4'b0000: begin // AND
                            res = src_a & src_b;
                            if (funct[0]) begin
                                N = res[31];
                                Z = (res == 32'b0);
                            end
                        end
                        4'b1100: begin // ORR
                            res = src_a | src_b;
                            if (funct[0]) begin
                                N = res[31];
                                Z = (res == 32'b0);
                            end
                        end
                    endcase

                    if (rd == 4'd15) begin
                        regs[15]      = res;
                        next_pc_taken = 1;
                    end else begin
                        regs[rd] = res;
                    end
                end

                // Memory Access: LD (LDR), ST (STR)
                2'b01: begin
                    src_a = (rn == 4'd15) ? pc_p8 : regs[rn];
                    addr  = src_a + {20'b0, instr[11:0]};
                    if (funct[0]) begin // LD
                        res = dmem[addr[31:2]];
                        if (rd == 4'd15) begin
                            regs[15]      = res;
                            next_pc_taken = 1;
                        end else begin
                            regs[rd] = res;
                        end
                    end else begin // ST
                        dmem[addr[31:2]] = (rd == 4'd15) ? pc_p8 : regs[rd];
                    end
                end

                // Branch: BEQ / B
                2'b10: begin
                    src_b         = {{6{instr[23]}}, instr[23:0], 2'b00};
                    regs[15]      = pc_p8 + src_b;
                    next_pc_taken = 1;
                end
            endcase
        end

        if (!next_pc_taken)
            regs[15] = pc_p4;
    endfunction
endclass

// ============================================================================
// 3. SCOREBOARD: So sánh tự động DUT với Reference Model
// ============================================================================
class arm_scoreboard;
    int pass_cnt = 0;
    int fail_cnt = 0;

    function void check(arm_transaction tr, arm_ref_model ref_m, string tc_name);
        bit    err = 0;
        string msg = "";

        // 1. Kiểm tra PC kế tiếp
        if (tr.dut_regs[15] !== ref_m.regs[15]) begin
            err = 1;
            msg = {msg, $sformatf("\n   [MISMATCH PC] DUT=0x%08h | REF=0x%08h",
                                  tr.dut_regs[15], ref_m.regs[15])};
        end

        // 2. Kiểm tra Register File R0..R14
        for (int i = 0; i < 15; i++) begin
            if (tr.dut_regs[i] !== ref_m.regs[i]) begin
                err = 1;
                msg = {msg, $sformatf("\n   [MISMATCH R%0d] DUT=0x%08h | REF=0x%08h",
                                      i, tr.dut_regs[i], ref_m.regs[i])};
            end
        end

        // 3. Kiểm tra thanh ghi cờ trạng thái
        if (tr.dut_flags !== {ref_m.N, ref_m.Z, ref_m.C, ref_m.V}) begin
            err = 1;
            msg = {msg, $sformatf("\n   [MISMATCH FLAGS] DUT=%b | REF=%b",
                                  tr.dut_flags, {ref_m.N, ref_m.Z, ref_m.C, ref_m.V})};
        end

        // 4. Kiểm tra Data Memory khi có lệnh ST
        if (tr.mem_write) begin
            bit [31:0] ref_word = ref_m.dmem[tr.mem_addr[31:2]];
            if (tr.dut_mem_word !== ref_word) begin
                err = 1;
                msg = {msg, $sformatf("\n   [MISMATCH DMEM[0x%02h]] DUT=0x%08h | REF=0x%08h",
                                      tr.mem_addr, tr.dut_mem_word, ref_word)};
            end
        end

        if (err) begin
            fail_cnt++;
            $display("[FAIL] %-12s | PC=0x%02h | Instr=0x%08h (%-4s)%s",
                     tc_name, tr.pc, tr.instr, tr.get_mnemonic(), msg);
        end else begin
            pass_cnt++;
            $display("[PASS] %-12s | PC=0x%02h | Instr=0x%08h (%-4s) | ALURes=0x%08h | NextPC=0x%02h",
                     tc_name, tr.pc, tr.instr, tr.get_mnemonic(), tr.alu_result, tr.dut_regs[15]);
        end
    endfunction
endclass

// ============================================================================
// 4. COVERAGE COLLECTOR: Theo dõi đủ 5 hạng mục coverage của Phần III.4
//    (Tương thích 100% ModelSim Intel FPGA Starter Edition 10.5b)
// ============================================================================
class arm_coverage;
    // 1. Instruction coverage (7/7 lệnh)
    bit cov_add, cov_sub, cov_and, cov_or, cov_ld, cov_st, cov_beq;
    // 2. Branch coverage (BEQ taken & not-taken)
    bit cov_beq_taken, cov_beq_not_taken;
    // 3. Memory coverage (LD/ST, nhiều địa chỉ & mẫu dữ liệu)
    bit cov_mem_addr_zero, cov_mem_addr_mid, cov_mem_addr_high;
    bit cov_mem_data_zero, cov_mem_data_nonzero;
    // 4. Operand coverage (toán hạng 0, bằng nhau, khác nhau, mẫu bit biên/âm)
    bit cov_op_zero, cov_op_equal, cov_op_diff, cov_op_bitpattern;
    // 5. Integration coverage
    bit cov_integration;

    function void sample(arm_transaction tr, string tc_name, bit [31:0] src_a, bit [31:0] src_b);
        bit [1:0] op    = tr.instr[27:26];
        bit [5:0] funct = tr.instr[25:20];

        if (tc_name == "TC6_INTEG") cov_integration = 1;

        case (op)
            2'b00: begin
                case (funct[4:1])
                    4'b0100: cov_add = 1;
                    4'b0010: cov_sub = 1;
                    4'b0000: cov_and = 1;
                    4'b1100: cov_or  = 1;
                endcase
                if (src_a == 32'b0 || src_b == 32'b0) cov_op_zero = 1;
                if (src_a == src_b)                   cov_op_equal = 1;
                else                                  cov_op_diff  = 1;
                if (src_a[31] == 1'b1 || src_b == 32'hFF || src_b == 32'hAA || src_b == 32'h55)
                    cov_op_bitpattern = 1;
            end
            2'b01: begin
                if (funct[0]) begin
                    cov_ld = 1;
                    if (tr.mem_rdata == 32'b0) cov_mem_data_zero    = 1;
                    else                       cov_mem_data_nonzero = 1;
                end else begin
                    cov_st = 1;
                    if (tr.mem_wdata == 32'b0) cov_mem_data_zero    = 1;
                    else                       cov_mem_data_nonzero = 1;
                end
                if (tr.mem_addr == 32'h00)      cov_mem_addr_zero = 1;
                else if (tr.mem_addr == 32'hFC) cov_mem_addr_high = 1;
                else                            cov_mem_addr_mid  = 1;
            end
            2'b10: begin
                if (tr.instr[31:28] == 4'b0000) begin
                    cov_beq = 1;
                    if (tr.cond_ex) cov_beq_taken     = 1;
                    else            cov_beq_not_taken = 1;
                end
            end
        endcase
    endfunction

    function void report();
        int instr_hits  = cov_add + cov_sub + cov_and + cov_or + cov_ld + cov_st + cov_beq;
        int branch_hits = cov_beq_taken + cov_beq_not_taken;
        int mem_hits    = cov_mem_addr_zero + cov_mem_addr_mid + cov_mem_addr_high +
                          cov_mem_data_zero + cov_mem_data_nonzero;
        int op_hits     = cov_op_zero + cov_op_equal + cov_op_diff + cov_op_bitpattern;
        int total_hits  = instr_hits + branch_hits + mem_hits + op_hits + cov_integration;
        int total_bins  = 7 + 2 + 5 + 4 + 1; // 19 bins

        $display("----------------------------------------------------------------------");
        $display(" COVERAGE SUMMARY (THEO PHAN III.4 DE BAI)");
        $display("----------------------------------------------------------------------");
        $display(" 1. Instruction Coverage : %0d/7 (%0.1f%%) [ADD=%0b SUB=%0b AND=%0b OR=%0b LD=%0b ST=%0b BEQ=%0b]",
                 instr_hits, instr_hits*100.0/7.0,
                 cov_add, cov_sub, cov_and, cov_or, cov_ld, cov_st, cov_beq);
        $display(" 2. Branch Coverage      : %0d/2 (%0.1f%%) [TAKEN=%0b NOT_TAKEN=%0b]",
                 branch_hits, branch_hits*100.0/2.0, cov_beq_taken, cov_beq_not_taken);
        $display(" 3. Memory Coverage      : %0d/5 (%0.1f%%) [ADDR0=%0b MID=%0b HIGH=%0b DATA0=%0b DATA!=0=%0b]",
                 mem_hits, mem_hits*100.0/5.0,
                 cov_mem_addr_zero, cov_mem_addr_mid, cov_mem_addr_high,
                 cov_mem_data_zero, cov_mem_data_nonzero);
        $display(" 4. Operand Coverage     : %0d/4 (%0.1f%%) [ZERO=%0b EQUAL=%0b DIFF=%0b PATTERN=%0b]",
                 op_hits, op_hits*100.0/4.0,
                 cov_op_zero, cov_op_equal, cov_op_diff, cov_op_bitpattern);
        $display(" 5. Integration Coverage : %0d/1 (%0.1f%%)",
                 cov_integration, cov_integration*100.0);
        $display(" => TOTAL FUNCTIONAL COVERAGE: %0d/%0d (%0.2f%%)",
                 total_hits, total_bins, total_hits*100.0/total_bins);
    endfunction
endclass

// ============================================================================
// 5. TOP TESTBENCH MODULE (DRIVER + MONITOR + TEST SUITE)
// ============================================================================
module testbench_arm_control;
    logic        clk;
    logic        reset;
    logic [31:0] WriteData;
    logic [31:0] DataAdr;
    logic        MemWrite;

    // Khởi tạo DUT
    top dut (
        .clk       (clk),
        .reset     (reset),
        .WriteData (WriteData),
        .DataAdr   (DataAdr),
        .MemWrite  (MemWrite)
    );

    // Tạo xung clock 100 MHz (chu kỳ 10ns)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    arm_ref_model   ref_model;
    arm_scoreboard  scb;
    arm_coverage    cov;
    arm_transaction tr;

    // ------------------------------------------------------------------------
    // DRIVER: Xóa bộ nhớ, nạp chương trình và cấp tín hiệu Reset
    // ------------------------------------------------------------------------
  task automatic clear_system();
    ref_model.hard_reset();
    for (int i = 0; i < 64; i++) begin
        dut.imem.RAM[i] = 32'hE0800000; // NOP: ADD R0, R0, R0
        dut.dmem.RAM[i] = 32'h00000000;
    end
    for (int i = 0; i < 15; i++) begin
        dut.arm.dp.rf.rf[i] = 32'h00000000;
    end
endtask

task automatic apply_reset();
    reset = 1'b1;
    ref_model.cpu_reset();
    @(posedge clk);
    #1;
    reset = 1'b0;
endtask

    // ------------------------------------------------------------------------
    // MONITOR & STEP: Quan sát tín hiệu trước và sau cạnh lên clock
    // ------------------------------------------------------------------------
    task automatic step_and_check(string tc_name);
        bit [31:0] obs_src_a, obs_src_b;
        tr = new();

        // Lấy mẫu tín hiệu tổ hợp trước sườn lên clock
        @(negedge clk);
        tr.pc         = dut.PC;
        tr.instr      = dut.Instr;
        tr.reg_write  = dut.arm.RegWrite;
        tr.rd         = dut.Instr[15:12];
        tr.reg_data   = dut.arm.dp.Result;
        tr.alu_result = dut.DataAdr;
        tr.alu_flags  = dut.arm.ALUFlags;
        tr.mem_write  = dut.MemWrite;
        tr.mem_addr   = dut.DataAdr;
        tr.mem_wdata  = dut.WriteData;
        tr.mem_rdata  = dut.ReadData;
        tr.pc_src     = dut.arm.PCSrc;
        tr.cond_ex    = dut.arm.ctrl.cl.CondEx;
        obs_src_a     = dut.arm.dp.SrcA;
        obs_src_b     = dut.arm.dp.SrcB;

        // Cạnh lên clock: DUT chốt trạng thái mới vào PC, RegFile, DMEM, Flags
        @(posedge clk);
        #1;

        tr.dut_regs[15] = dut.PC;
        for (int i = 0; i < 15; i++)
            tr.dut_regs[i] = dut.arm.dp.rf.rf[i];
        tr.dut_flags    = dut.arm.ctrl.cl.Flags;
        tr.dut_mem_word = dut.dmem.RAM[tr.mem_addr[31:2]];

        // Mô hình tham chiếu thực thi độc lập và Scoreboard đối chiếu
        ref_model.step(tr.instr);
        scb.check(tr, ref_model, tc_name);
        cov.sample(tr, tc_name, obs_src_a, obs_src_b);
    endtask

    // ------------------------------------------------------------------------
    // TEST CASES: Theo đúng Test Plan Phần III
    // ------------------------------------------------------------------------
    initial begin
        ref_model = new();
        scb       = new();
        cov       = new();

        $display("======================================================================");
        $display(" BAT DAU MO PHONG KIEM CHUNG ARM SINGLE-CYCLE PROCESSOR (7 LENH)");
        $display("======================================================================");

        // --------------------------------------------------------------------
        // TC1: ADD / SUB (Toán hạng 0, bằng nhau, âm/dương, giá trị biên)
        // --------------------------------------------------------------------
        $display("\n--- [TC1] ADD & SUB TEST CASES ---");
        clear_system();
        dut.imem.RAM[0] = 32'hE2801000; // ADD  R1, R0, #0   -> R1 = 0 (toán hạng 0)
        dut.imem.RAM[1] = 32'hE280200F; // ADD  R2, R0, #15  -> R2 = 15 (số dương)
        dut.imem.RAM[2] = 32'hE0823002; // ADD  R3, R2, R2   -> R3 = 30 (bằng nhau)
        dut.imem.RAM[3] = 32'hE0524002; // SUBS R4, R2, R2   -> R4 = 0, Z=1, C=1
        dut.imem.RAM[4] = 32'hE2505001; // SUBS R5, R0, #1   -> R5 = -1 (0xFFFFFFFF), N=1
        dut.imem.RAM[5] = 32'hE0856002; // ADD  R6, R5, R2   -> R6 = 14 (âm + dương)
        dut.imem.RAM[6] = 32'hE28070FF; // ADD  R7, R0, #255 -> R7 = 255 (biên imm8)
        apply_reset();
        repeat (7) step_and_check("TC1_ADDSUB");

        // --------------------------------------------------------------------
        // TC2: AND / OR (Mẫu toàn 0, toàn 1 byte thấp, bit xen kẽ, 1 bit 1)
        // --------------------------------------------------------------------
        $display("\n--- [TC2] AND & OR LOGIC TEST CASES ---");
        clear_system();
        dut.imem.RAM[0] = 32'hE28010AA; // ADD R1, R0, #0xAA -> 10101010
        dut.imem.RAM[1] = 32'hE2802055; // ADD R2, R0, #0x55 -> 01010101
        dut.imem.RAM[2] = 32'hE2803001; // ADD R3, R0, #0x01 -> 00000001
        dut.imem.RAM[3] = 32'hE0014002; // AND R4, R1, R2    -> 0x00 (toàn 0)
        dut.imem.RAM[4] = 32'hE0025003; // AND R5, R2, R3    -> 0x01 (chỉ 1 bit 1)
        dut.imem.RAM[5] = 32'hE1816002; // ORR R6, R1, R2    -> 0xFF (toàn 1 byte thấp)
        dut.imem.RAM[6] = 32'hE1847000; // ORR R7, R4, R0    -> 0x00 (toán hạng 0)
        apply_reset();
        repeat (7) step_and_check("TC2_LOGIC");

        // --------------------------------------------------------------------
        // TC3: LD / ST (Nhiều địa chỉ, dữ liệu 0 & khác 0, ghi đè, đọc lại)
        // --------------------------------------------------------------------
        $display("\n--- [TC3] LD & ST MEMORY TEST CASES ---");
        clear_system();
        dut.imem.RAM[0] = 32'hE2801000; // ADD R1, R0, #0
        dut.imem.RAM[1] = 32'hE28020A5; // ADD R2, R0, #0xA5
        dut.imem.RAM[2] = 32'hE280305A; // ADD R3, R0, #0x5A
        dut.imem.RAM[3] = 32'hE5801000; // ST  R1, [R0, #0]    -> DMEM[0x00] = 0
        dut.imem.RAM[4] = 32'hE5802004; // ST  R2, [R0, #4]    -> DMEM[0x04] = 0xA5
        dut.imem.RAM[5] = 32'hE5803004; // ST  R3, [R0, #4]    -> Ghi đè DMEM[0x04] = 0x5A
        dut.imem.RAM[6] = 32'hE58020FC; // ST  R2, [R0, #0xFC] -> Biên trên DMEM[0xFC] = 0xA5
        dut.imem.RAM[7] = 32'hE5904000; // LD  R4, [R0, #0]    -> R4 = 0
        dut.imem.RAM[8] = 32'hE5905004; // LD  R5, [R0, #4]    -> R5 = 0x5A (đọc sau ghi đè)
        dut.imem.RAM[9] = 32'hE59060FC; // LD  R6, [R0, #0xFC] -> R6 = 0xA5
        apply_reset();
        repeat (10) step_and_check("TC3_MEM");

        // --------------------------------------------------------------------
        // TC4: BEQ (Branch Not-Taken khi khác nhau & Taken khi bằng nhau)
        // --------------------------------------------------------------------
        $display("\n--- [TC4] BEQ BRANCH TEST CASES (TAKEN & NOT-TAKEN) ---");
        clear_system();
        dut.imem.RAM[0] = 32'hE2801005; // PC=0x00: ADD  R1, R0, #5
        dut.imem.RAM[1] = 32'hE2802007; // PC=0x04: ADD  R2, R0, #7
        dut.imem.RAM[2] = 32'hE0513002; // PC=0x08: SUBS R3, R1, R2 -> Z=0 (khác nhau)
        dut.imem.RAM[3] = 32'h0A000001; // PC=0x0C: BEQ  +1         -> NOT-TAKEN
        dut.imem.RAM[4] = 32'hE0514001; // PC=0x10: SUBS R4, R1, R1 -> Z=1 (bằng nhau)
        dut.imem.RAM[5] = 32'h0A000001; // PC=0x14: BEQ  +1         -> TAKEN (nhảy tới 0x20)
        dut.imem.RAM[6] = 32'hE2805063; // PC=0x18: ADD  R5, R0, #99 (bị bỏ qua)
        dut.imem.RAM[7] = 32'hE2805063; // PC=0x1C: ADD  R5, R0, #99 (bị bỏ qua)
        dut.imem.RAM[8] = 32'hE2805009; // PC=0x20: ADD  R5, R0, #9  (đích nhảy)
        apply_reset();
        repeat (7) step_and_check("TC4_BEQ");

        // --------------------------------------------------------------------
        // TC5: RESET & SEQUENTIAL (Reset giữa chừng và chạy lại từ đầu)
        // --------------------------------------------------------------------
        $display("\n--- [TC5] RESET & SEQUENTIAL EXECUTION ---");
        clear_system();
        dut.imem.RAM[0] = 32'hE2801011; // ADD R1, R0, #0x11
        dut.imem.RAM[1] = 32'hE2802022; // ADD R2, R0, #0x22
        dut.imem.RAM[2] = 32'hE0813002; // ADD R3, R1, R2
        apply_reset();
        repeat (2) step_and_check("TC5_RUN1");
        $display("   >>> Kich hoat Reset giua chung va kiem tra trang thai khoi tao <<<");
        apply_reset();
        if (dut.PC !== 32'h0) begin
            $display("[FAIL] PC khong tro ve 0 sau Reset!");
            scb.fail_cnt++;
        end else begin
            $display("[PASS] PC tro ve 0x00000000 sau Reset thanh cong.");
            scb.pass_cnt++;
        end
        repeat (3) step_and_check("TC5_RUN2");

        // --------------------------------------------------------------------
        // TC6: INTEGRATION PROGRAM (Nạp từ memfile.dat - kết hợp đủ 7 lệnh)
        // --------------------------------------------------------------------
        $display("\n--- [TC6] INTEGRATION PROGRAM (MEMFILE.DAT - DU 7 LENH) ---");
        clear_system();
        $readmemh("memfile.dat", dut.imem.RAM);
        apply_reset();
        repeat (11) step_and_check("TC6_INTEG");

        // --------------------------------------------------------------------
        // BÁO CÁO TỔNG KẾT & COVERAGE
        // --------------------------------------------------------------------
        $display("\n======================================================================");
        $display(" KET QUA KIEM CHUNG CUOI CUNG (FINAL VERIFICATION REPORT)");
        $display("======================================================================");
        $display(" Tong so buoc kiem tra : %0d", scb.pass_cnt + scb.fail_cnt);
        $display(" PASS                  : %0d", scb.pass_cnt);
        $display(" FAIL                  : %0d", scb.fail_cnt);
        cov.report();
        $display("======================================================================");
        if (scb.fail_cnt == 0)
            $display(" KET LUAN: ALL TESTS PASSED (100%% KHOP REFERENCE MODEL)!");
        else
            $display(" KET LUAN: CO %0d LOI CAN KIEM TRA LAI!", scb.fail_cnt);
        $display("======================================================================\n");

        $finish;
    end
endmodule