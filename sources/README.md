# CBM-II source/build project

This directory is the build project root. The public project README and our
technical/licensing documents are one level above, in [../README.md](../README.md)
and [../docs/](../docs/).

From this directory, existing commands remain:

```sh
./cores/cbm2/build.sh --pack
./cores/cbm2/pack.sh /absolute/path/to/cbm2.bit
```

`sdk.pin` and `cores/cbm2/tools/sdk-0.6.3-cbm2.patch` identify the unchanged
SDK dependency and its local source overlay. Builds/downloads go to `build/`
and `.sdk/` here; these generated directories are not release source files.
All imported files retain their original copyright/license notices.
