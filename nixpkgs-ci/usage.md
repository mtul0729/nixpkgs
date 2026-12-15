# 操作流程

改控制面、新增或修包的操作顺序。分支生命周期见 [branches.md](branches.md)，本地环境见
[local.md](local.md)，流水线机制和运行见 [ci.md](ci.md)，与 nixpkgs 社区互动见
[community.md](community.md)，贡献规则见 [nixpkgs-contributing.md](nixpkgs-contributing.md)。

## 改 `master` 上的文档和 CI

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

## 新增或修改软件包

承载 `master` 的主 checkout 不切到包分支，也不在这里改包。所有 `pkg/*`、`fix/*`、`pr/*`
工作都在独立 worktree 中做。从 `upstream/nixos-unstable` 建 topic 分支，先 fetch，再创建：

```bash
timeout 120 git fetch upstream nixos-unstable
git worktree add ../pkg-<name> -b pkg/<name> upstream/nixos-unstable
```

只新增或修改 `pkgs/by-name/<shard>/<name>/`。要改已有的包就在原处改，不要把已有包换个名字
拷过来，也不要加平行的 `<name>-git` 属性：它们会形成另一套 derivation，既不被原包的缓存
覆盖，也会让更新和 review 分不清哪个才是这个包。

1. 声明 `passthru.updateScript = nix-update-script { ... };`，否则机器人不知道怎样更新它。
   `extraArgs` 只在 release feed 需要时加：标签列表被非版本 tag 污染时用 `--version-regex`，
   跟 commit 时用 `--version=branch=<branch>`；哪些分支可以跟踪见下面的 *分支与补丁*。
   自定义脚本的入口和哈希规则见 [`ci.md`](ci.md) 的 *自定义 update script*。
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
5. 按 [`branches.md`](branches.md) 的 *推送与重建* 推送分支，然后启动一次更新：

   ```bash
   gh workflow run update.yml -R mtul0729/nixpkgs -f only=<branch>
   ```

   在 leg 里确认构建成功且分支已经前进；只看到 workflow 启动不算完成。验证一次不带
   `branches.toml` 的改动时用 `build-branch`，不要为了试一下就登记一个长期分支。日志判读和
   重试步骤见 [`ci.md`](ci.md) 的 *运行和排查*。

包不符合现有接入形状时，按 [`ci.md`](ci.md) 的 *接入包* 顺序处理。

### 分支与补丁

`--version=branch=<branch>` 只用于上游长期维护的发布线或主线。一个分支在上游 remote 上、
名字看起来稳定，或只是某个 PR 的目标分支，都不因此成为包的基线：`feat/`、`fix/`、topic
和 PR 分支是临时改动，不写进源或更新器。

需要尚未发布的改进时，按这个顺序选打包形状：

1. 最新 release 已包含改动：源跟 release。
2. patch 能落在最新 release 上：源跟 release，改动做成包内 patch。
3. patch 只能落在长期主线提交上：源跟主线提交，版本按主线提交标记，`updateScript` 继续跟
   主线，不跟带来改动的临时分支。
4. 改动无法整理成可维护的 patch：不要假装它属于上游稳定源；停下来说明缺什么，由人决定是否
   等待发布或改变方案。

`updateScript` 永远跟踪包的长期基线，patch 是包自己的维护内容。patch 只带构建和运行所必需的
改动，并写明基线、来源（commit/PR）和可以删除的条件。基线更新导致 patch 失配时应让 CI 失败
并修 patch，不能把更新器改去跟临时分支。

### 修复构建失败的包

`update` 不会把构建失败的 candidate 留在 `pkg/*` 上。要迭代：

1. fetch 分支，把它检出到独立 worktree：

   ```bash
   timeout 120 git fetch origin pkg/<name>
   git worktree add ../fix-<name> -b fix/<name> origin/pkg/<name>
   ```

2. 修包，跑上面的求值检查，再跑 `nixfmt`。
3. 用 [`branches.md`](branches.md) 的 *推送与重建* 里的 `--force-with-lease` 形式把 `HEAD`
   推到 `pkg/<name>`。
4. 在当前 `nixos-unstable` 上重建 candidate 并检查，不运行 `nix-update`：

   ```bash
   gh workflow run update.yml -R mtul0729/nixpkgs \
     -f only=pkg/<name> -f verify_only=true
   ```

5. 确认构建并缓存成功后再集成；`integrate` 会自动跟随 `update` 运行，也可以手动启动。

不要用 `--impure`、本地覆盖或关掉检查让失败的构建通过。包构建不了，就保留分支并如实报告。
`doCheck = false` 是 `pkg/` 分支上有意为之的 fork 政策，不是构建失败的变通方案，见
[`ci.md`](ci.md) 的 *`pkg/` 分支上的测试*。
