TOP      := fpga_frame
PART     := xc6slx16-ftg256-2

SRC_DIR   := source
BUILD_DIR := build
LOG_DIR   := log

# Locate source files and constraints inside source/
V_FILES   := $(shell find $(SRC_DIR) -name "*.v")
SV_FILES  := $(shell find $(SRC_DIR) -name "*.sv")
SVH_FILES := $(shell find $(SRC_DIR) -name "*.svh")
UCF_FILE  := $(SRC_DIR)/ports.ucf

# Map each source/*.sv to build/*_sv2v.v
TRANSLATED_V := $(patsubst $(SRC_DIR)/%.sv,$(BUILD_DIR)/%_sv2v.v,$(SV_FILES))
ALL_V_FILES  := $(V_FILES) $(TRANSLATED_V)

.PHONY: all program clean clean_full $(BUILD_DIR) $(LOG_DIR)

# Default target: build bitstream
all: $(BUILD_DIR) $(LOG_DIR) $(BUILD_DIR)/$(TOP)_routed.bit

# Create build and log directories
$(BUILD_DIR) $(LOG_DIR):
	@mkdir -p $@
	@echo "*" > $@/.gitignore

# Pattern rule: transpile each .sv file into build/<name>_sv2v.v
$(BUILD_DIR)/%_sv2v.v: $(SRC_DIR)/%.sv $(SVH_FILES) | $(BUILD_DIR) $(LOG_DIR)
	@sv2v $(SVH_FILES) $< -w $@

# Generate XST script inside build/ (paths are relative to build/)
$(BUILD_DIR)/implement.ifn: | $(BUILD_DIR) $(LOG_DIR)
	@echo "set -xsthdpdir xst_work" > $@
	@echo "run" >> $@
	@echo "-ifn implement.prj" >> $@
	@echo "-p $(PART)" >> $@
	@echo "-ofn $(TOP)" >> $@
	@echo "-ifmt mixed" >> $@
	@echo "-opt_mode speed" >> $@
	@echo "-opt_level 2" >> $@
	@echo "-bufg 0" >> $@
	@echo "-top $(TOP)" >> $@

# Generate project file list inside build/ (paths are relative to build/)
$(BUILD_DIR)/implement.prj: $(ALL_V_FILES) | $(BUILD_DIR) $(LOG_DIR)
	@rm -f $@
	@$(foreach file, $(ALL_V_FILES), echo "verilog work ../$(file)" >> $@;)

# Run all Xilinx ISE tools inside build/ and move logs/reports to log/
$(BUILD_DIR)/$(TOP)_routed.bit: $(BUILD_DIR)/implement.ifn $(BUILD_DIR)/implement.prj $(UCF_FILE)
	@cd $(BUILD_DIR) && xst -ifn implement.ifn -ofn ../$(LOG_DIR)/implement.log
	@cd $(BUILD_DIR) && ngdbuild -p $(PART) -uc ../$(UCF_FILE) $(TOP) -sd .
	@cd $(BUILD_DIR) && map -w -pr b $(TOP).ngd -o $(TOP).ncd $(TOP).pcf
	@cd $(BUILD_DIR) && par -ol std -w $(TOP).ncd $(TOP)_routed $(TOP).pcf
	@cd $(BUILD_DIR) && bitgen -w -b -g UnusedPin:Pullnone -g compress -g Reset_on_err:Yes -g configrate:26 -g spi_buswidth:1 -g startupclk:cclk -g binary:yes $(TOP)_routed.ncd $(TOP)_routed $(TOP).pcf
	@mv -f $(BUILD_DIR)/*.bld $(BUILD_DIR)/*.mrp $(BUILD_DIR)/*.par $(BUILD_DIR)/*.drc $(BUILD_DIR)/*.bgn $(BUILD_DIR)/*.xrpt $(LOG_DIR)/ 2>/dev/null || true
	@echo "setMode -bs" > $(BUILD_DIR)/impact.cmd
	@echo "setCable -port auto" >> $(BUILD_DIR)/impact.cmd
	@echo "Identify -inferir" >> $(BUILD_DIR)/impact.cmd
	@echo "identifyMPM" >> $(BUILD_DIR)/impact.cmd
	@echo "assignFile -p 1 -file $(TOP)_routed.bit" >> $(BUILD_DIR)/impact.cmd
	@echo "Program -p 1" >> $(BUILD_DIR)/impact.cmd
	@echo "quit" >> $(BUILD_DIR)/impact.cmd
	@cd $(BUILD_DIR) && impact -batch impact.cmd > ../$(LOG_DIR)/impact.log
	@mv -f $(BUILD_DIR)/_impactbatch.log $(LOG_DIR)/ 2>/dev/null || true

# Remove build directory only
clean:
	@rm -rf $(BUILD_DIR)

# Remove both build and log directories
clean_full:
	@rm -rf $(BUILD_DIR) $(LOG_DIR)
