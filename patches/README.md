# Patches

Kernel patch series based on Linux 7.3.7 (`v7.3.7`). See [docs/en/patches.md](../docs/en/patches.md) / [docs/zh-CN/patches.md](../docs/zh-CN/patches.md) for the topic table.

- Most directories are topic snapshots generated with `git format-patch`; `l11/` is a plain source diff for the Plasma Settings build patch.
- Later series may depend on earlier ones; check with `git apply --check` and run `tools/kernel/gate-a.sh` before building.
- Debug-only series are not included in this public repository.
- Patch metadata is preserved as exported; not every historical/local snapshot carries `Signed-off-by`. The project is licensed GPL-2.0-only.
