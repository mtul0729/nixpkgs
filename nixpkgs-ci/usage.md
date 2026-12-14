# 日常操作

新增和修包、本地使用、已知的坑。设计见 [README.md](README.md)，CI 细节见 [ci.md](ci.md)。

## 新增软件包

1. 从上游 `nixos-unstable` 建一个分支，加 `pkgs/by-name/<shard>/<name>/package.nix`。
2. 声明 `passthru.updateScript`，除非你想手工钉住它。
3. 确保求值不需要 import-from-derivation（见 [`ci.md`](ci.md) 的
   *为什么不允许 import-from-derivation*）。
4. 本地检查 —— 这些命令能抓住 CI 会拒绝的东西：

   ```bash
   nix-instantiate --eval --strict --option allow-import-from-derivation false -A <pkg>.drvPath
   nix-build -A <pkg> --no-out-link
   # Rust only: proves nix-update can bump the vendor hash
   nix-instantiate --eval --strict --raw -A <pkg>.cargoDeps.vendorStaging.outputHash
   ```

5. 在 `master` 的 `nixpkgs-ci/branches.toml` 里加一个带分支名的 `[[branch]]` 表；只有
   by-name 发现看不见的属性才需要 `attrs`。几个属性共享一个定义时，把它们一起列进
   `[[branch.unit]]`，让它们作为一个组被更新和调度。
6. `gh workflow run update.yml -R mtul0729/nixpkgs -f only=<branch>`，然后确认包被构建了
   （看 leg 的日志）并且进了缓存（见 [`ci.md`](ci.md) 的 *检查缓存*）。

### 修复构建失败的包

`update` 绝不会在分支上留下坏 commit：构建失败，什么都不 commit，leg 报一个 `update-failed`
issue。要迭代：

1. `git fetch origin pkg/<name>`
2. `git worktree add ../fix-<name> -b fix/<name> origin/pkg/<name>`
3. 修，然后跑上面 *新增软件包* 里的检查，外加 `nixfmt`
4. 用 `AGENTS.md` 里的 `--force-with-lease` 形式把 `HEAD` 推到 `pkg/<name>`
5. `gh workflow run update.yml -R mtul0729/nixpkgs -f only=pkg/<name> -f verify_only=true`
   在当前的 `nixos-unstable` 上重建 candidate 并跑两项检查，不碰 `nix-update`（约 2-3 分钟）
6. `gh workflow run integrate.yml -R mtul0729/nixpkgs` 把它发布进 `integration`

不要用 `--impure` 或本地覆盖让失败的构建通过。包构建不了，就别动分支，如实说明。
`doCheck = false` 是 `pkg/` 分支上有意为之的 fork 政策（见 [`ci.md`](ci.md) 的
*`pkg/` 分支上的测试*），不是构建失败的变通方案。

## 本地使用这个 fork

仓库很大（约 4.4 GB 历史），所以不要为了第二个工作副本再 clone 一次 —— 加一个 git worktree，
它共享对象库：

```bash
git fetch upstream
git worktree add ../nixpkgs-fork -b <branch> upstream/nixos-unstable
```

这个 sandbox 把地址空间限制在 4 GB，比仓库还小，所以重的 `git` 操作必须在限制之外跑：

```bash
systemd-run --user --quiet --pipe --wait --collect bash -c 'cd ../nixpkgs-fork && git ...'
```

编辑和 `nix build` 不受影响。

## 已知的坑

- CI commit 的消息在每次 rebase 时都会被 amend，而 rebase 那一步每次都追加一行新的
  `[skip ci]` —— 追加之前先清掉旧的，否则消息每小时长一行。
- 推 `integration` 需要 `PUSH_TOKEN`（带 `workflow` scope 的 PAT）。`GITHUB_TOKEN` 会被拒，
  因为该分支引入了 workflow 文件。
- shallow clone 不能被安全地 amend：在浅边界上 `git commit --amend` 会丢掉父提交，产生一段
  无关历史。这个 checkout 在 2026-11-12 被 unshallow，应该保持这样；重新加 `--depth` 会同时
  恢复那个危险和那份昂贵的边界列表 —— 后者曾让每次 fetch 看起来都卡住。
- `nixpkgs` 有自己的 `ci/` 目录；个人文件属于 `nixpkgs-ci/`。
- 上游的 `.gitignore` 忽略 `/AGENTS.md`。忽略规则不作用于已跟踪文件，所以这个文件正常
  commit；这条规则只意味着新建的副本必须用 `git add -f AGENTS.md` 加进去。这个 fork 不为它
  修改 `.gitignore`。
- 带 `nix-shell` shebang（`#!nix-shell -p ...`）的 `updateScript` 会在脚本正文运行之前求值
  `import <nixpkgs>`。CI runner 没有 `NIX_PATH`，所以这类脚本需要在 shebang 里带
  `-I nixpkgs=.`（helix 就是这么做的），否则它们根本到不了包逻辑就失败。
