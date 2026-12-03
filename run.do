# Xoa thu vien work cu neu ton tai va tao moi
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# Bien dich RTL va Testbench (SystemVerilog)
vlog -sv single_cycle_arm_ch7.sv
vlog -sv imem.sv
vlog -sv dmem.sv
vlog -sv top.sv
vlog -sv testbench_arm_control.sv

# Khoi chay mo phong va luu waveform + transcript log
vsim -voptargs=+acc work.testbench_arm_control -wlf vsim.wlf -l simulation_transcript.txt

# Them cac tin hieu quan trong vao cua so Wave
add wave -divider "CLOCK & RESET"
add wave -radix hexadecimal /testbench_arm_control/clk
add wave -radix hexadecimal /testbench_arm_control/reset

add wave -divider "FETCH & INSTRUCTION"
add wave -radix hexadecimal /testbench_arm_control/dut/PC
add wave -radix hexadecimal /testbench_arm_control/dut/Instr

add wave -divider "CONTROL SIGNALS"
add wave /testbench_arm_control/dut/arm/RegWrite
add wave /testbench_arm_control/dut/arm/ALUSrc
add wave /testbench_arm_control/dut/arm/MemWrite
add wave /testbench_arm_control/dut/arm/MemtoReg
add wave /testbench_arm_control/dut/arm/PCSrc
add wave -radix binary /testbench_arm_control/dut/arm/ALUControl
add wave -radix binary /testbench_arm_control/dut/arm/ALUFlags

add wave -divider "DATAPATH & MEMORY"
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/SrcA
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/SrcB
add wave -radix hexadecimal /testbench_arm_control/dut/DataAdr
add wave -radix hexadecimal /testbench_arm_control/dut/WriteData
add wave -radix hexadecimal /testbench_arm_control/dut/ReadData

add wave -divider "REGISTER FILE (R0 - R9)"
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[0]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[1]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[2]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[3]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[4]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[5]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[6]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[7]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[8]
add wave -radix hexadecimal /testbench_arm_control/dut/arm/dp/rf/rf[9]

# Chay toan bo testbench
run -all
wave zoom full