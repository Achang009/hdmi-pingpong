# 建立 Vivado 專案。用法二選一：
#   Vivado 開啟後在 Tcl Console 輸入：source C:/你的路徑/pong_hdmi/create_project.tcl
#   或命令列：vivado -mode batch -source create_project.tcl
set root [file normalize [file dirname [info script]]]

create_project pong_hdmi [file join $root vivado] -part xc7z020clg484-1 -force
set_property target_language VHDL [current_project]

add_files -norecurse [glob [file join $root src *.vhd]]
add_files -fileset constrs_1 -norecurse [file join $root constraints ego_xz7_pong.xdc]
add_files -fileset sim_1 -norecurse [glob [file join $root sim *.vhd]]

set_property top pong_top [get_filesets sources_1]
set_property top tb_game  [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "專案建立完成，按 Generate Bitstream 即可"
