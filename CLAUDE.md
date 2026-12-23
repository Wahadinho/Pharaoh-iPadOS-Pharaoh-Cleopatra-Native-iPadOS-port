# Pharaoh native Mac port

Goal: run Pharaoh Gold (Pharaoh + Cleopatra, GOG release) natively on the Mac by static recompilation: translate the x86 code in `Pharaoh.exe` to C with pcrecomp, then compile it against our own Mac host code.

State: early. The game's functions are being located; nothing is playable yet. Update this line as phases finish, and put results in `docs/`.

## Layout

| Folder | What | Rules |
|---|---|---|
| `tools/` | Our own code: analysis and lifting scripts | Edit here |
| `port/` | Our own code: the Mac side | Edit here |
| `docs/` | Plans and results | Edit here |
| `third_party/pcrecomp` | x86 to C translator and runtimes (submodule) | Keep unmodified; put changes in our own files |
| `original/game/` | The GOG game files | Read-only, private |
| `work/` | Generated: logs, translated code, Python venv | Private; never edit generated code by hand |

## Working with the binary

- `original/game/Pharaoh.exe` is a 32-bit x86 PE, image base `0x00400000`, code `0x00401000`-`0x0056F000`. SHA-256 starts `b21b7d719491bb45`. Addresses in our notes and scripts apply only to this build.
- Use `work/venv/bin/python` for the tools; it has `capstone`, `pefile` and `unicorn`.
- pcrecomp's pipeline is described in `third_party/pcrecomp/docs/PIPELINE.md`. `runtime/win32hle/README.md` there covers its Win32 implementation for non-Windows hosts.
- The sibling project `../Caesar IV` is a playable port built the same way. Look there for working examples before inventing something; its addresses and game-specific fixes don't apply here.

## Git

- `original/` and `work/` are ignored and must stay so: they hold the game and code translated from it. Don't paste translated functions into other files either. Facts about the binary, such as function addresses, are fine.
- After cloning: `git submodule update --init`.

## CodeGraph

This project is indexed (`.codegraph/`, ignored by git). `work/` is left out in `codegraph.json`, because it will hold large amounts of machine-translated code. On a fresh clone, run `codegraph init`.

- For "how does X work" or "where is X" questions, spawn an Explore agent and tell it to use `codegraph_explore` first, with `projectPath` set to this folder's absolute path. Don't call `codegraph_explore` or `codegraph_context` in the main session.
- In the main session, use only the targeted lookups: `codegraph query`, `node`, `callers`, `callees` and `impact`, as MCP tools if available, otherwise in the shell. Run `impact` before changing a shared symbol.
- If results look out of date, run `codegraph sync`.
