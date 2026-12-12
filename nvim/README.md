# Neovim on Niko

Build/test the Git-backed flake (`bash nvim/tests/smoke.sh`, `bash nvim/tests/smoke.sh dap`). Add new runtime files to Git (intent-to-add is sufficient for a local build) before rebuilding, or the Git flake will omit them. From the repository root, apply the validated build with `sudo nixos-rebuild switch --flake .#Niko`.

## Code inside Nix strings

Tree-sitter highlights Bash in common shell helpers and build hooks, including appended strings such as `postPatch = (previous.postPatch or "") + ''…'';`. It also highlights Lua in `lib.generators.mkLuaInline` calls. For other strings, annotate the language immediately before the string, for example:

```nix
extraLua = /* lua */ ''
  vim.opt.number = true
'';
```

Otter automatically attaches for Bash/Lua on opening or saving a regular `.nix` buffer up to 4,000 lines. It provides embedded completion and LSP features; it does not write the virtual files or format the embedded strings. `<leader>lo` enables Otter manually for recognized languages, and `:OtterDeactivate` turns it off for the buffer. Nix interpolation/escaping can still limit embedded diagnostics.

## Build & Debug

Save the source, set a breakpoint (`<leader>db`), then press `<leader>dc` and choose **Build & Debug**. The build runs asynchronously. Failed builds stop before the debugger starts; use `:copen` to inspect build output. Manual executable launch and attach remain available. Go builds on launch already; `<leader>dt` debugs the nearest Go test.

- **Rust:** uses Cargo's debug profile and reads executable paths from Cargo's output.
- **Standalone C/C++ and Zig:** compiles the saved source with debug information and uses a fresh temporary executable.
- **Zig projects:** runs the project's default `zig build` step with a fresh install prefix and offers the installed executables. The project controls optimization and debug symbols. If several targets are returned, the selection is remembered until Neovim exits.

For CMake/Make/Meson or a custom Rust/Zig target, put a `.nvim-dap-build.json` in the project directory. Example for an existing CMake debug build tree:

```json
{
  "command": ["cmake", "--build", "build", "--config", "Debug", "--target", "app"],
  "program": "build/app"
}
```

Use the actual executable path (some generators put it under `build/Debug`). The command is an argument array, not a shell string, and relative paths are based on the directory with the JSON file. Neovim asks before running this project-supplied command. As on the command line, only build projects you trust: Cargo and Zig build scripts can execute code.
