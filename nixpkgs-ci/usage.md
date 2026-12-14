# 日常操作

从新增和修包到本地 git 操作。分支模型见 [README.md](README.md)，流水线机制见
[ci.md](ci.md)，与 nixpkgs 社区互动见 [community.md](community.md)，贡献规则见
[nixpkgs-contributing.md](nixpkgs-contributing.md)。

## 在 `master` 上工作

`master` 承载 CI、文档和给 agent 用的工作流，不承载软件包代码。开始前先对齐远端：CI 每小时把
整个栈 rebase 到当前的 `nixos-unstable` 上并 force-push，所以本地历史经常分叉，`git pull` 和
`--ff-only` 都不适用。未推送的 commit 会被重放到远端尖端，已经随 CI rebase 合进去的会被跳过：

```bash
timeout 120 git fetch origin master
timeout 120 git rebase origin/master
```

有未提交的改动时先 commit 或 stash。完成一组相关改动后直接追加 commit，不要为了只留一条而
压平历史，也不要 amend 已发布的 commit。`nixpkgs-ci/` 和这份文档里的规则各自解释一个决定；
历史丢掉的“为什么”，以后只能重新踩一次坑才知道。CI 自己可以重写它生成的 `master` 历史，手工
操作不需要这样做。

推回 `master` 是普通的 fast-forward，不加 `--force`。推送被拒绝时，先
`timeout 120 git fetch origin master && timeout 120 git rebase origin/master`，再推。

`.github/workflows/` 里的文件需要带 `workflow` scope 的 `PUSH_TOKEN`。`GITHUB_TOKEN` 推包含
workflow 修改的 `master` 会被 GitHub 拒绝；这不是仓库权限问题，换 PAT 才能解决。

上游的 workflow 都已经手工禁用。它们不属于这个 fork 的流水线，重新启用会多出一套不由
`nixpkgs-ci/branches.toml` 驱动的任务。个人 workflow 和脚本放 `nixpkgs-ci/`，不要改上游的
`ci/`。

## 新增或修改软件包

从 `upstream/nixos-unstable` 建 topic 分支，第三个工作副本用 worktree。先 fetch，再创建：

```bash
timeout 120 git fetch upstream nixos-unstable
git worktree add ../pkg-<name> -b pkg/<name> upstream/nixos-unstable
```

只新增或修改 `pkgs/by-name/<shard>/<name>/`。要改已有的包就在原处改，不要把已有包换个名字
拷过来，也不要加平行的 `<name>-git` 属性：它们会形成另一套 derivation，既不被原包的缓存
覆盖，也会让更新和 review 分不清哪个才是这个包。

1. 声明 `passthru.updateScript = nix-update-script { ... };`，否则机器人不知道怎样更新它。
   `extraArgs` 只在 release feed 需要时加：标签列表被非版本 tag 污染时用 `--version-regex`，
   跟 commit 时用 `--version=branch=<branch>`。
2. **普通版本升级不要手工改。** 推分支，让 `update.yml` 在当前 `nixos-unstable` 上运行
   `nix-update`，验证它实际造出的 candidate，再推送。旧基线上算出的哈希在上游变动后可能已经
   失效，尤其是 cargo 的 vendor staging。

   同时改变构建方式时才手工改版本，例如新增依赖、换构建系统或需要重新生成 patch。这种改动
   超出了更新器能编辑的范围，所以先在 CI 会使用的基线上 rebase，再计算哈希。
3. 先跑求值检查；需要实际构建时再用完整检查。日常构建仍交给 CI：

   ```bash
   nix-instantiate --eval --strict --option allow-import-from-derivation false -A <pkg>.drvPath
   nix-instantiate --eval --strict --raw -A <pkg>.cargoDeps.vendorStaging.outputHash  # Rust

   nix-build -A <pkg> --no-out-link  # 确实需要本地构建时
   ```

   IFD 求值失败或 Rust 的 vendor hash 求不出来时不要推分支：CI 会以同样的方式失败。
4. 分支已经在 fork 上存在之后，再把它加入 `master` 上的 `nixpkgs-ci/branches.toml`。
   `integrate` 会 fetch 表里的每个分支，缺一个就中止整次运行。`attrs` 补上 by-name 路径
   发现不了的属性；一次 `nix-update` 会一起重写的属性放进同一个 `[[branch.unit]]`。
5. 按下面 *使用 git* 的形式推分支，然后启动一次更新：

   ```bash
   gh workflow run update.yml -R mtul0729/nixpkgs -f only=<branch>
   ```

   在 leg 里确认构建成功且分支已经前进；只看到 workflow 启动不算完成。验证一次不带
   `branches.toml` 的改动时用 `build-branch`，不要为了试一下就登记一个长期分支。

### 修复构建失败的包

`update` 不会把构建失败的 candidate 留在 `pkg/*` 上。要迭代：

1. fetch 分支，把它检出到独立 worktree：

   ```bash
   timeout 120 git fetch origin pkg/<name>
   git worktree add ../fix-<name> -b fix/<name> origin/pkg/<name>
   ```

2. 修包，跑上面的求值检查，再跑 `nixfmt`。
3. 用 *使用 git* 里的 `--force-with-lease` 形式把 `HEAD` 推到 `pkg/<name>`。
4. 在当前 `nixos-unstable` 上重建 candidate 并检查，不运行 `nix-update`：

   ```bash
   gh workflow run update.yml -R mtul0729/nixpkgs \
     -f only=pkg/<name> -f verify_only=true
   ```

5. 确认构建并缓存成功后再集成；`integrate` 会自动跟随 `update` 运行，也可以手动启动。

不要用 `--impure`、本地覆盖或关掉检查让失败的构建通过。包构建不了，就保留分支并如实报告。
`doCheck = false` 是 `pkg/` 分支上有意为之的 fork 政策，不是构建失败的变通方案，见
[`ci.md`](ci.md) 的 *`pkg/` 分支上的测试*。

## `updateScript` 细则

- CI 没有 `NIX_PATH`。`#!nix-shell -p ...` 的 shebang 会在脚本正文之前求值
  `import <nixpkgs>`，所以脚本要在 shebang 里带 `-I nixpkgs=.`。`nix-update` 默认把
  `--file` 设为 `<nixpkgs>`，自定义脚本里显式传 `--file .`。可参考
  `pkgs/by-name/he/helix/update.sh`。
- 先做一条便宜的 `git ls-remote` 快路径：钉住的 commit 没变就退出，别每小时为 prefetch 或
  重新生成依赖付钱。helix 已经有这种形状。
- 改写 commit-ish 字段（`rev`，或 `src` 跟随的 `buildCommit`）的脚本，必须在调用
  `nix-update` **之前**写入它。`nix-update` 从 checkout 里的 `<pkg>.src` 重算哈希；事后才改
  commit 会让哈希仍指向上一个源。
- `nix-update` 1.16.0 对 `tag` 和 `rev` 的处理不同，照 [`ci.md`](ci.md) 的更新一节写。
- 共享的 `sources` fetch 配基于路径的 `src` 时，`nix-update` 只能改 `version`，没有可 bump 的
  `outputHash`。这是 `pkgs/README.md` 的 *Automatic package updates* 所说的自定义 update
  script 情形：哈希由脚本自己维护，不要围着默认更新器的限制拼临时改法。

## 包不适合流水线时

先修流水线这一侧。这个机器人服务于 nixpkgs 惯例，不是让包反过来迁就机器人。按下面的顺序
处理：

1. **声明属性。** `[[branch]]` 的 `attrs` 可以点名 `all-packages.nix` 或其它 by-name 发现机制
   看不见的属性。只写兄弟文件（例如 `channels.json`）的更新也必须点名它的包，否则 diff 里
   没有 `package.nix` 路径，机器人不知道要验证谁。一次更新会一起改写的属性放进
   `[[branch.unit]]`；unit 的检查间隔只限制 `nix-update`，不会跳过每小时的 rebase 和构建。
2. **写 update script。** `passthru.updateScript = ./update.sh` 是文档提供的扩展点，用于默认
   启发式无法处理、但包结构本身合理的情况。
3. **最后才改包的结构。** 把包搬进 `pkgs/by-name` 是选择接入自动更新的一种方式，不是义务。
   `all-packages.nix` 里带自定义参数的 `callPackage` 可能被 `.override` 使用；“机器人看不见”
   不足以成为搬动它的理由。

动布局之前先读 `pkgs/README.md` 的 *Automatic package updates* 和
`pkgs/by-name/README.md`。一项改动如果在上游 PR 里难以自圆其说，在 fork 里通常也站不住。

不要为了缩小闭包覆盖依赖的默认构建选项。没有别的包消费的变体会产生一个无人共享缓存的
derivation，每次依赖更新都要重新编译；见 [README.md](README.md) 的 *模型*。

## 分支卫生

推 topic 分支之前，先看机器人在它与当前基线的 merge base 之间实际会认为它携带了什么：

```bash
timeout 120 git fetch upstream nixos-unstable
base=$(timeout 120 git merge-base upstream/nixos-unstable pkg/<name>)
timeout 120 git diff --name-only --diff-filter=AM "$base" pkg/<name> \
  -- 'pkgs/by-name/*/*/package.nix'
```

正常结果是一到两个包路径。几百个路径说明分支还带着旧 `nixos-unstable` 的结构，必须在当前
上游尖端重建。重建的是分支对基线的有效改动，不是把旧基线整个搬过来。低层 tree 操作可以
把包目录的最终内容放到新基线上：

```bash
base=$(git rev-parse upstream/nixos-unstable)
idx=$(mktemp)
GIT_INDEX_FILE=$idx git read-tree "$base"
git ls-tree -r pkg/<name> -- pkgs/by-name/<shard>/<name> |
  while read -r mode type sha path; do
    GIT_INDEX_FILE=$idx git update-index --add --cacheinfo "$mode,$sha,$path"
  done
tree=$(GIT_INDEX_FILE=$idx git write-tree)
commit=$(git commit-tree "$tree" -p "$base" -m "<pkg>: <version>")
```

这只搬了包目录。分支还改了包外的文件时，新增和修改的文件也要写进同一棵 tree；删除或只改
共享文件一部分的内容（例如从 `pkgs/top-level/aliases.nix` 删掉一个 `throw` 别名）不能靠
复制旧文件完成，要把那段有效 diff 应用到新基线。推之前检查 `git diff "$base" "$commit"`，
确认没有带回旧基线，也没有漏掉 patch、删除的别名或其它辅助文件。然后用下面 *使用 git* 的
lease 形式替换旧分支尖端。

## 让 `pkg/` 分支跟随上游 PR

同一个包既由 fork 发布，又有一个长期开着的上游 PR 时，把 `pkg/<name>` 的内容分成两层：

- **upstream-bound commits**：准备交给上游的改动，放在历史前面；
- **fork-only commits**：上游不会接受、只留在 fork 的改动，叠在它后面。

`pr/<name>-<ver>` 是前一层在 `upstream/master` 上的副本。只有 PR 会跨多次修改持续存在时才需要
这个结构；一次性提取或两边内容已经相同，不需要维护两层历史。

上游 review 改动或版本更新后，在新的 `nixos-unstable` 上重建 fork 分支：

```bash
git fetch upstream
git switch -c tmp/<name>-pr upstream/nixos-unstable
git cherry-pick <PR 的第一条 commit>^..<PR 的尖端>
git rebase --onto tmp/<name>-pr <旧 upstream-bound 尖端> pkg/<name>
```

这里同样要取 PR 的 commit 范围，不能只取尖端。`pr/*` 从 `upstream/master` 长出，它的尖端
不是 `nixos-unstable` 的祖先；直接把 PR 分支当作 base，会把 master 领先的内容全部算进
`pkg/*` 的 diff。经过这次重建，upstream-bound 表示 PR 相对当前 `nixos-unstable` 的有效改动，
不再是原来的 commit 对象。

release note 是常见冲突点：PR 把条目写进当时的周期文件，而 `nixos-unstable` 上同一文件可能
还是旧骨架。保留分支里的版本，把该条目放进正确标题下。其他冲突在 fork-only commit 中解决，
不要为了消除冲突而手工重写 upstream-bound，也不要改 PR 副本去迁就 fork；上游内容由人决定。

推之前确认分支只包含预期历史，并且相对 PR 只多出 fork-only 改动：

```bash
git log --oneline upstream/nixos-unstable..pkg/<name>
git diff <PR 的尖端>...pkg/<name>
base=$(git merge-base upstream/nixos-unstable pkg/<name>)
git diff --name-only --diff-filter=AM "$base" pkg/<name> \
  -- 'pkgs/by-name/*/*/package.nix'
```

包的 `README.md` 要说明哪些内容交给上游、哪些只留在 fork；只剩 fork-only 改动后删除已经无用
的划分。`pkgs/by-name/si/siyuan/README.md` 和 `pkgs/by-name/ma/magpie/README.md` 是例子。

上游合并后，已进入上游的 commit 会在 rebase 时被跳过：

```bash
git fetch upstream
git switch pkg/<name>
git rebase upstream/nixos-unstable
git log --oneline upstream/nixos-unstable..pkg/<name>
```

如果上游合并的版本与 PR 不同，直接采用上游版本并删掉我们的版本，不要逐行解决成上游的
样子。只改变 commit 布局不会改变包的有效 diff，因此不需要清理 `ci-failed`；机制见
[`ci.md`](ci.md)。

## 验证一次运行

要构建不在 `branches.toml` 里的分支 —— 试 patch、评估 PR、检查 rebase —— 把它推到 fork，
运行 `build-branch`。它按原样构建，把结果缓存进 `mtul`，不喂给 `update` 或 `integration`：

```bash
gh workflow run build-branch.yml -R mtul0729/nixpkgs \
  -f branch=test/<pkg>-<topic> -f attrs='<pkg> <pkg>.passthru.server'
```

不给 `attrs` 时，它构建 merge base 以来新增或修改的 by-name 包。评估分支不属于
`branches.toml`；登记后 `update` 才会移动它的版本和基线。

```bash
gh run list -R mtul0729/nixpkgs --limit 5
gh run view <id> -R mtul0729/nixpkgs --log --job=<job id>
```

在 `update` 日志里找 `branches: ...`、`updatable: [...]`，以及 `<pkg>: already at
<version>`、`更新单元 ... 未到检查时间`、`pushed <pkg>: <old> -> <new>`。只有构建并推送成功的
leg 才会移动分支。`already at` 不移动基线；如果基线和分支冲突已被自动消解，candidate 会
构建并推送，日志写 `<branch>: 基线冲突已自动消解，构建后推送`。`updatable` 有几百项时，
分支的 merge base 已经错了，按 *分支卫生* 重建。

`ci-failed/<branch>/<pkg>/<content-hash>` tag 是人的闸门，机制见 [`ci.md`](ci.md)。要重试
同一个 candidate，必须明确决定并删除那个确切的 tag：

```bash
timeout 120 git push <fork> :refs/tags/ci-failed/<branch>/<pkg>/<content-hash>
```

在 `integrate` 里，`will build: ...` 列出合并后携带的属性；不在列表里的包没有被检查。绿色的
run 也不等于 store path 已可替代，按 [`ci.md`](ci.md) 的 *检查缓存* 查 `.narinfo`。

## 本地使用这个 fork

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

**常规构建属于 CI。** `nixpkgs-ci` 构建分支声明的每个属性并放进 `mtul.cachix.org`，本地
工作是求值、检查和读取缓存。要证明某个 store path 已经缓存，用 `--max-jobs 0`，让它 substitute
或者失败，而不是悄悄开始编译：

```bash
nix-build -A <pkg> --no-out-link --max-jobs 0
```

路径不存在就触发 workflow。只有准备上游 PR 时才需要 fetch 或 diff `upstream/master`；这个
fork 的流水线始终基于 `nixos-unstable`。

## 使用 git

分支、commit 和推送都用普通 git，不要靠记忆猜标志；`git help <command>` 是权威。

- **先想清楚范围，再找 sha。** `upstream/nixos-unstable..pkg/<name>` 表示“这个分支在基线之上
  加了什么”，每次 fetch 后仍然成立。复制下来的 commit id 是冻结位置，会过期。
- **推送新分支**用显式 refspec，保留本地名字：

  ```bash
  timeout 120 git push origin HEAD:refs/heads/pkg/<name>
  ```

- **更新已有分支**用带旧值的 lease，绝不用裸 `--force`：

  ```bash
  timeout 120 git fetch origin pkg/<name>
  old=$(git rev-parse origin/pkg/<name>)
  timeout 120 git push --force-with-lease=refs/heads/pkg/<name>:"$old" \
    origin HEAD:refs/heads/pkg/<name>
  ```

  不修改 remote 配置。需要直接用 GitHub URL 推送时，仍保留同样的显式 lease：

  ```bash
  timeout 120 git push --force-with-lease=refs/heads/pkg/<name>:"$old" \
    https://x-access-token:$(gh auth token)@github.com/mtul0729/nixpkgs.git \
    HEAD:refs/heads/pkg/<name>
  ```

- **rebase 到新基线**时，用
  `timeout 120 git rebase --onto upstream/nixos-unstable <old-base> pkg/<name>`，或分支本来就
  基于该尖端时直接 `timeout 120 git rebase upstream/nixos-unstable`。已经作为 PR 发布过的
  分支不能随手重写；确实要更新时仍使用上面的 lease 形式。

## 已知的坑

- CI commit 的消息在每次 rebase 时都会被 amend，而 rebase 那一步每次都追加一行新的
  `[skip ci]`。追加之前先清掉旧的，否则消息每小时长一行。
- `integration` 和 `master` 都带 workflow 文件，推它们需要 `PUSH_TOKEN`。`GITHUB_TOKEN`
  会被 GitHub 拒绝，原因在 *在 `master` 上工作*。
- nixpkgs 有自己的 `ci/` 目录；个人文件属于 `nixpkgs-ci/`。
- 上游的 `.gitignore` 忽略 `/AGENTS.md`。忽略规则不影响已跟踪的文件，所以这个文件正常
  commit；从零创建副本时才需要 `git add -f AGENTS.md`。不要为它修改 `.gitignore`。
