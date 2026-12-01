TOP := fpga_frame_tb

FILES += -i $(CURDIR)/tb
FILES += $(shell find $(CURDIR)/source -maxdepth 1 -mindepth 1 -name "*.sv")
FILES += $(shell find $(CURDIR)/tb -maxdepth 1 -mindepth 1 -name "*.sv")

.DEFAULT_GOAL = help

.PHONY: simulate
simulate:
	@make -s clean
	@mkdir -p build
	@echo "*" > build/.gitignore
	@cd build && xvlog -sv $(FILES)
	@cd build && xelab $(TOP) -s snap_$(TOP) -debug all
	@cd build && xsim snap_$(TOP) -R

.PHONY: clean
clean:
	@rm -rf build

.PHONY: help
help:
	@echo ""
	@echo "SystemVerilog UART simulation project (Xilinx Vivado Simulator)"
	@echo "  make simulate TOP=<TOP_MODULE_NAME>   # Simulate module (default: $(TOP))"
	@echo "  make clean                            # Remove temporary build files"
	@echo ""
