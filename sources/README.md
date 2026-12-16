# Ingredients

| Tool | Purpose |
| --- | --- |
| Linux OS, compatible with Vivado 2024.1 | The OS (I use Ubuntu) |
| AMD/Xilinx Vivado 2024.1, with Artix-7 support | Build the FPGA bitstream |
| Docker Engine | Run the pinned application build environment |
| Python 3.11 or newer | Build scripts, TOML parsing and `.cor` packaging |
| Git | Obtain sources and apply the SDK patch |
| GNU Make | Build TRX64 CBM2 menu application |
| Bash and standard Linux utilities | Includes `tar`, `find`, `realpath` and `flock` |

The Docker image supplies the RISC-V GCC/Newlib toolchain.
The scripts download the exact SDK specified by `sources/sdk.pin`.

Note: Repackaging an existing FPGA bitstream does not require Vivado.

### Optional: test suite

To run the source checks and simulations, also install:

- g++
- GHDL, mcode backend
- Icarus Verilog, including `vvp`
- Verilator


# Build

Run these commands from the repository root.

### Full build

Build the FPGA bitstream, application and core package:  

```sh
./sources/cores/cbm2/build.sh --pack
```

### Reuse an existing bitstream

This does not require Vivado.  
This rebuilds the application (only), then packages it with a previously built bitstream:  

```sh
./sources/cores/cbm2/pack.sh /absolute/path/to/cbm2.bit
```



This should produce the `cbm2.cor` file.  
