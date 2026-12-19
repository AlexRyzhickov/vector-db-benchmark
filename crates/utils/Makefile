BIN := utils
HERE := $(CURDIR)
WORKSPACE := $(abspath $(HERE)/../..)
BIN_DIR := $(WORKSPACE)/bin

.PHONY: build-linux-x86 clean

# Built only for the bench platform, via `cross` (see ../../make/dev.mk).
build-linux-x86: TARGET := x86_64-unknown-linux-gnu
build-linux-x86:
	cd $(WORKSPACE) && cross build --release --locked --target $(TARGET) --manifest-path $(HERE)/Cargo.toml
	mkdir -p $(BIN_DIR)
	cp $(WORKSPACE)/target/$(TARGET)/release/$(BIN) $(BIN_DIR)/$(BIN)

clean:
	rm -f $(BIN_DIR)/$(BIN)
