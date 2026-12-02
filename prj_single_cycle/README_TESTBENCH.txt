================================================================================
MO TA KIEN TRUC MOI TRUONG KIEM CHUNG (VERIFICATION ARCHITECTURE)
================================================================================

1. TAP LENH DUOC KIEM CHUNG (7 LENH CO BAN)
- ADD : Cong hai thanh ghi hoac thanh ghi voi hang so 8-bit.
- SUB : Tru hai toan hang (ho tro hau to S de cap nhat co N, Z, C, V).
- AND : Phep AND tung bit.
- OR  : Phep OR tung bit (ma lenh ARM: ORR).
- LD  : Doc du lieu 32-bit tu Data Memory vao thanh ghi (ARM: LDR).
- ST  : Ghi du lieu 32-bit tu thanh ghi ra Data Memory (ARM: STR).
- BEQ : Re nhanh co dieu kien khi co Z = 1 (hai toan hang truoc do bang nhau).

2. CAU TRUC CAC KHOI TRONG TESTBENCH (testbench_arm_control.sv)
- Driver (clear_system, apply_reset):
  Tao xung clock 10ns, cap tin hieu reset dong bo/bat dong bo va nap ma may
  vao Instruction Memory.
- Monitor (step_and_check):
  Lay mau tin hieu to hop (PC, Instr, RegWrite, ALUResult, MemWrite, DataAdr,
  WriteData, CondEx) truoc canh len clock va thu thap trang thai thanh ghi/RAM
  cua DUT sau canh len clock.
- Reference Model (class arm_ref_model):
  Mo hinh phan mem doc lap mo phong chinh xac trang thai PC, 16 thanh ghi,
  64 o nho Data Memory va 4 co trang thai (N, Z, C, V) theo dac ta ARM.
- Scoreboard (class arm_scoreboard):
  Tu dong doi chieu trang thai DUT voi Reference Model sau tung chu ky lenh.
  In thong bao [PASS] hoac [FAIL] kem chi tiet thanh ghi/dia chi sai lech.
- Coverage Collector (class arm_coverage):
  Theo doi 5 hang muc do phu: 7/7 lenh, nhanh Taken/Not-Taken, bien dia chi
  bo nho (0x00, trung gian, 0xFC) va mau du lieu, toan hang 0/bang nhau/am,
  va chuong trinh tich hop.

3. DANH SACH KICH BAN KIEM THU (TEST SUITE)
- TC1_ADDSUB : Kiem thu phep cong/tru voi so 0, hai so bang nhau, so am (-1),
               so duong va gia tri bien 255.
- TC2_LOGIC  : Kiem thu AND/OR voi mau bit xen ke (0xAA, 0x55), toan 0, toan 1.
- TC3_MEM    : Kiem thu ST/LD tai dia chi 0x00, 0x04, 0xFC; ghi de va doc lai.
- TC4_BEQ    : Kiem thu re nhanh BEQ cho ca 2 truong hop Not-Taken va Taken.
- TC5_RESET  : Kiem thu reset khoi dong, reset giua chừng va chay tuan tu lai.
- TC6_INTEG  : Nap tep memfile.dat chay chuong trinh tich hop du 7 lenh.
================================================================================