# orca-ide

Orca IDE（[orca.dev](https://onorca.dev)，`stablyai/orca`）的 Linux 预编译 `.deb` 打包。
属性名用 `orca-ide`，避免覆盖 nixpkgs 的 GNOME Orca 屏幕阅读器 `orca`。

实现移植自 [`numtide/llm-agents.nix` 的 `packages/orca`](https://github.com/numtide/llm-agents.nix/blob/main/packages/orca/package.nix)
（MIT），按本 fork 的 `pkgs/by-name` 与 `update.sh` 约定改造成单平台 `fetchurl` +
`hashes.json` 双平台哈希。`orca-ide` 启动桌面应用，`orca` 是 CLI。

打包要点：

- 保留上游 `opt/Orca` 相对布局；删除需要 setuid root 的 `chrome-sandbox` 与
  `koffi` 的 musl 运行库。
- `dontStrip = true`、`dontAutoPatchelf = true`，`postFixup` 只对当前 glibc
  平台与架构的 ELF 调用 `autoPatchelf`，排除 `orcad-template/**`（远程宿主
  二进制按 sha256 校验，不能改写）。
- `ORCA_COMPUTER_DESKTOP_SCRIPT_PROVIDER_PATH` 指向带 PyGObject 的
  `python3.withPackages` 封装；NixOS 上启用 `services.gnome.at-spi2-core.enable = true`
  后 computer-use 才能访问 AT-SPI。

`resources/package-type` 继承上游的 `deb`，应用内自更新会被
`isExternallyManagedLinuxInstall()` 判为外部管理并禁用下载；更新走本分支的
`update.sh` 与 fork CI（由 `nixpkgs-ci/branches.toml` 调度）。
