================================================================================
HUONG DAN CHAY MO PHONG KIEM CHUNG ARM SINGLE-CYCLE PROCESSOR
Cong cu: ModelSim Intel FPGA Starter Edition 10.5b
================================================================================

1. DANH SACH TEP TIN TRONG THU MUC
- single_cycle_arm_ch7.sv : Ma nguon RTL bo xu ly ARM Single-Cycle (7 lenh).
- imem.sv                 : Bo nho lenh (Instruction Memory, 64 x 32-bit).
- dmem.sv                 : Bo nho du lieu (Data Memory, 64 x 32-bit).
- top.sv                  : Module ket noi CPU ARM voi IMEM va DMEM.
- memfile.dat             : Ma may Hex cho chuong trinh tich hop 7 lenh.
- testbench_arm_control.sv: Moi truong kiem chung (Driver, Monitor, Reference
                            Model, Scoreboard, Coverage & Test Cases).
- run.do                  : Script tu dong bien dich, mo phong va xuat log/wave.

2. CACH CHAY BANG GIAO DIEN MODELSIM (GUI)
Buoc 1: Mo phan mem ModelSim Intel FPGA 10.5b.
Buoc 2: Tren thanh menu, chon File -> Change Directory... va tro den thu muc
        chua cac tep tin nay.
Buoc 3: Tai cua so Transcript (phia duoi), go lenh:
        do run.do
Buoc 4: Quan sat ket qua PASS/FAIL va bao cao Coverage tren cua so Transcript.
        Toan bo log duoc tu dong luu vao tep "simulation_transcript.txt" va
        dang song duoc luu vao tep "vsim.wlf".

3. CACH CHAY BANG DONG LENH (COMMAND LINE / BATCH MODE)
Mo Command Prompt / Terminal tai thu muc du an va chay:
        vsim -c -do "do run.do; quit"
================================================================================