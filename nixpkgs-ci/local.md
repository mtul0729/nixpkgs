# 本地环境

这个 checkout 的仓库形状、资源限制和本地构建边界。工作流见 [usage.md](usage.md)，分支操作见
[branches.md](branches.md)，缓存检查见 [ci.md](ci.md)。

## 仓库与 remote

仓库很大，几个 GB 的 packfile 加上完整 commit 历史让全历史遍历很慢。给会走网络或遍历大历史的
git 命令加 `timeout`；`git log` 带范围或 `-n`，不要盲目迭代 `git log --all`。

两个 remote 都是带 `blob:none` 的 promisor remote，但 commit 历史是完整的。旧的
`.git/shallow` 曾在 2026-11-12 被移除；有浅边界时，每次 fetch 都要发送完整边界列表，GitHub
花几分钟算 pack。现在 `test ! -e .git/shallow` 和
`git rev-list --max-parents=0 <rev>` 都能成功。绝不要为了省钱加 `--depth=1`：切口会留下一个
新的浅根，之后的普通 fetch 不会移除它，只有 `--unshallow` 能撤销。

`.git/config` 有意限制 `upstream` 的 fetch：它只映射 `nixos-unstable`，否则
`git fetch --all` 会拉下约 290 个无关分支。需要改变时用 `git config --local`，不要手改
`.git/config`。

## worktree 与资源上限

不要再 clone 一份；用 worktree，它共享对象库：

```bash
timeout 120 git fetch upstream nixos-unstable
git worktree add ../nixpkgs-fork -b <branch> upstream/nixos-unstable
```

这个 sandbox 把地址空间限制在 4 GB，比仓库还小，所以重的 git 操作要在限制之外跑：

```bash
systemd-run --user --quiet --pipe --wait --collect bash -c \
  'cd ../nixpkgs-fork && git ...'
```

编辑和 `nix build` 不受这个限制影响。

## 交给人 review

改动已经是某个 worktree 里的普通文件时，直接给出那个 worktree 和全部待读文件的绝对路径。
如果改动只在分支或提交里，先用 `git worktree list` 查是否已有可用的工作区；没有就为待审
commit 建一个 detached worktree，避免和分支或 CI 争用检出：

```bash
git worktree add --detach ../review-<topic> <commit>
git -C ../review-<topic> status --short
```

多个待读文件一次列全，由用户用自己的编辑器打开。不要默认把完整文件导出到 `/tmp`：副本脱离
worktree，看不到真实 diff、相对路径的 import 和相邻文件，也容易在后续改动后过期。`git show`
用来查一次提交改了什么，不用来替代完整文件的阅读界面。

## 构建与缓存

**常规构建属于 CI。** `nixpkgs-ci` 构建分支声明的每个属性并放进 `mtul.cachix.org`，本地
工作是求值、检查和读取缓存。要证明某个 store path 已经缓存，用 `--max-jobs 0`，让它 substitute
或者失败，而不是悄悄开始编译：

```bash
nix-build -A <pkg> --no-out-link --max-jobs 0
```

路径不存在就触发 workflow。只有准备上游 PR 时才需要 fetch 或 diff `upstream/master`；这个
fork 的流水线始终基于 `nixos-unstable`。

## 文件忽略

上游的 `.gitignore` 忽略 `/AGENTS.md`。忽略规则不影响已跟踪的文件，所以这个文件正常
commit；从零创建副本时才需要 `git add -f AGENTS.md`。不要为它修改 `.gitignore`。
