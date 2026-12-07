set -e
ghdl -a --std=08 ../../../../../../../rtl/vhdl/code/pkg/core/vhdl_pkg.vhd
ghdl -a --std=08 ../../../../../../../rtl/vhdl/code/pkg/peripheral/wb/peripheral_wb_pkg.vhd
ghdl -a --std=08 ../../../../../../../rtl/vhdl/code/peripheral/wb/peripheral_gpio_wb.vhd
ghdl -a --std=08 ../../../../../../../verification/types/application/peripheral/wb/peripheral_design.vhd
ghdl -a --std=08 ../../../../../../../verification/types/library/peripheral/wb/peripheral_model.vhd
ghdl -a --std=08 ../../../../../../../verification/types/library/peripheral/wb/peripheral_testbench.vhd
