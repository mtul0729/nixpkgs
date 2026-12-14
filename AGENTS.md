# AGENTS.md

在这个 fork 里工作的 agent 的规则。`nixpkgs-ci/README.md` 讲设计；这个文件是清单。

软件包代码本身仍按上游 nixpkgs 的政策写 —— 但**两套规则冲突时，以这个 fork 为准**。目前有意
偏离上游的只有披露范围：评论、review 和 issue 不带披露句，理由和替代做法见 *与上游打交道*。

## 设计之前先读文档

这个月有两次重新设计，本来只要先读文档就能避免。在提出结构改动、更新机制或 CI 变通方案之前，
先读：

- `pkgs/README.md` —— 打包规则，以及描述 `passthru.updateScript` 的
  *Automatic package updates* 一节
- `pkgs/by-name/README.md` —— by-name 结构要求什么，以及什么时候适合把包搬过去
- `doc/stdenv/passthru.chapter.md` —— `passthru.updateScript` 和其他 passthru 钩子
- `doc/contributing/` —— review 与 PR 的惯例

`nixpkgs-ci/nixpkgs-conventions.md` 是上面这些文件里我们真正用到过的那部分的摘要，带指回原文的
指针。它是地图，不是替代品：它和上游文件冲突时，以上游文件为准。

文档已经覆盖的情形就照文档做。在确认文档里的机制确实存在之前，不要围绕一个工具（我们的或上游
的）的限制去发明变通方案。工具行为同理：读 `--help` 或源码，不要假设。`nix-update` 不能 bump
基于路径的 `src`，就是在两次错误猜测之后这样确认的。

这条规则也管**一个包怎么构建**，不只是怎么组织：

- `doc/hooks/` —— 每个 setup hook 都在 `<name>.section.md` 里写明了它已经提供哪些 phase，
  实现就在旁边的 `hook.sh`。手写 `installPhase` 通常意味着漏了钩子自带的安装步骤，或者指错了
  目录，而不是钩子坏了。
- `doc/languages-frameworks/` —— 各生态的惯例。
- **下结论说某件事不可能之前，先和语料对比。**

  ```bash
  grep -rl '<hook or framework>' pkgs/by-name --include=package.nix
  ```

  没有任何别的包用过的技巧，是诊断错了的证据，不是别人都没发现的证据。写这个包时跑一次，
  提上游之前再跑一次。

## 不变量

- `master` 只放 CI 文件和文档，绝不放软件包代码。它可以有多条 commit；要紧的是它始终基于当前的
  `nixos-unstable`，CI 每小时重建一次。正常追加 commit，不要靠 amend 维持单条。
- 软件包代码永远不上 `master`。一个包一个 topic 分支。
- **topic 分支必须从流水线使用的分支（`nixos-unstable`）长出来**，不能从 `master` 长出来。
  它不必跟在上游尖端：`update` 会基于那一次运行取到的 unstable 造一个私有 candidate，只有包
  真的变了才推。发布时 `integrate` 把每个分支压成一条生成的 commit；它从不重写 topic 分支
  自己的历史。
- **`ci-failed` 是人的闸门。** 同一个 candidate 绝不自动重试，移动上游基线或更新兄弟包都不会让
  它的 tag 失效。人要决定：改包、换基线，还是删 tag。分支的基线只在两种情况下自动移动：
  包更新成功，或者 rebase 冲突是上游 bump 了同一个包 —— 上游只动了
  `version`/`hash`/`rev`/`tag` 这类行，分支尖端更新，并且生成的 candidate 能构建。其他任何
  基线冲突都是人的决定。
- **`integration` 只在构建之后发布。** 消费者钉的是这个分支，所以推送要留在 `nix-build` 之后：
  缓存还没填满的 rev 会让每个消费者都去本地编译。构建失败时分支就停在最后一个构建成功的 rev，
  下一个小时再试。
- 个人文件放 `nixpkgs-ci/`。不要碰上游的 `ci/` 目录。
- 上游每个 workflow 都已经是 `disabled_manually`。不要重新启用任何一个；`nixpkgs-ci` 是唯一
  该跑的。

## Worktree

仓库根目录是 `master` 上文档的长期视图。它必须保持为 `origin/master` 的干净 checkout，
`master` 已检出。其他 agent 可能同时在用同一个 checkout，所以它永远不是编辑面：不要在那里改
文件、不要在那里 commit、不要在那里检出 topic 分支。

每一次编辑，包括对 `master` 的编辑，都在专属的 git worktree 里做。编辑前先跑 `git status
--short`；checkout 不干净就放着别动，从想要的 base 新建一个 worktree。

```bash
# Package code: the same base the CI pipeline uses.
git fetch upstream
git worktree add /tmp/ws-<package> -b pkg/<name> upstream/nixos-unstable

# Documentation or CI files destined for master.
git fetch origin master
git worktree add /tmp/ws-docs-<topic> -b docs/<topic> origin/master
```

继续已有的工作，就把它的分支检出到 worktree，而不是新建一个：

```bash
git fetch origin <branch>
git worktree add /tmp/ws-<name> <branch>
```

照常在这个 worktree 里 commit。没有单独的“封装”步骤：commit 一推出去就算发布，之后发现的问题
进新的 commit。工作完成后删掉 worktree：

```bash
git worktree remove /tmp/ws-<name>     # add --force if it holds ignored build output
```

master 的 worktree 推完自己的 commit 之后，刷新根 checkout 的只读视图，但不要在根 checkout
里编辑：

```bash
git status --short                     # 必须为空；根 checkout 是只读视图
git fetch origin master
git reset --hard origin/master         # 在根 checkout 里执行
```

不能写 `git merge --ff-only`：CI 每小时把整个栈 rebase 到新的 `nixos-unstable` 上并
force-push，远端历史因此被重写，本地的 `master` 从来不是新尖端的祖先，fast-forward 按设计
就不可能成功。`reset --hard` 只会丢掉在根 checkout 里手工做过的改动 —— 那里本来就不该有；
`git status --short` 不为空时先停下来，不要 reset。旧 HEAD 仍在 reflog 里
（`git reset --hard HEAD@{1}` 可取回）。rebase 在这里没有好处：它会把内容已经在新历史里的
旧 CI commit 逐条重放，patch 相同的被丢掉、不同的则把同样的内容再做一遍，而且要为每个中间
commit 从 partial clone 取树 —— 这个 checkout 要的是“对齐视图”，不是“整合分叉”。

## 在 master 上工作

不要在根 checkout 里编辑 `master`。它是 *Worktree* 一节说的那份干净视图。一个会话的第一次编辑
之前，先从当前远端尖端建一个 master worktree：

```bash
git fetch origin master
git worktree add /tmp/ws-docs-<topic> -b docs/<topic> origin/master
cd /tmp/ws-docs-<topic>
# edit
git commit -m "<what and why>"
git push origin HEAD:master
```

`master` 的职责是承载 CI workflow、`branches.toml` 和这份文档。没有人消费它的 commit：
`integration` 是 `nixos-unstable` 加上各个 topic 分支构建出来的，那些分支并不从 `master`
长出来。

那次推送是 fast-forward：不加 `--force`，不重写更早的 commit。CI 每小时把整个栈 rebase 到
当前的 `nixos-unstable` 上并 force-push 结果，所以上游在你脚下动了的话，rebase 在那里发生
—— 或者推之前在本地 `git rebase upstream/nixos-unstable`。

不要为了只留一条 commit 而把历史压平，也不要 amend 已发布的 commit。这个文件和
`nixpkgs-ci/README.md` 里每条规则都值得单独一条 commit；压平会丢掉“为什么”，重写远端 commit
意味着 force-push，而它已经让我们吃过 stale-lease 失败和丢掉一个上午的亏。

## 分支卫生

往 topic 分支推任何东西之前，先看机器人会认为这个分支带了什么：

```bash
base=$(git merge-base upstream/nixos-unstable <branch>)
git diff --name-only --diff-filter=AM "$base" <branch> -- 'pkgs/by-name/*/*/package.nix'
```

一个包分支列出一到两个路径。几百个说明分支是在 `nixos-unstable` 基线之前的老结构，必须重建：

```bash
GIT_INDEX_FILE=/tmp/idx git read-tree 09063bd1          # current nixos-unstable tip
git ls-tree -r <branch> -- pkgs/by-name/<shard>/<name> \
  | while read -r mode type sha path; do
      GIT_INDEX_FILE=/tmp/idx git update-index --add --cacheinfo "$mode,$sha,$path"; done
GIT_INDEX_FILE=/tmp/idx git write-tree     # -> tree
git commit-tree <tree> -p 09063bd1 -m "<pkg>: <version>"
```

然后用 `--force-with-lease=refs/heads/<branch>:<old sha>` force-push 新的 commit。
分支需要的其他文件（从 `pkgs/top-level/aliases.nix` 删掉的别名、一个 patch）必须用同样的方式
加进 index —— 只拷 `pkgs/by-name/...` 会静默丢掉它们。`magpie` 需要把上游给已移除同名包留的
throw 别名删掉。

## 与上游打交道

上游不只是 PR —— 在别人的 PR 下评论、开 issue 也算，而且都要先搜索。披露范围由这个 fork 自己
定，不照搬上游：commit 带 `Assisted-by:`，PR 正文带一句披露，**评论、review、issue 不带**
（理由见 `nixpkgs-ci/upstream.md` 的 *基本规则*）。流程 —— 开 PR、在别人的 PR 上协调、开
issue —— 在 [`nixpkgs-ci/upstream.md`](./nixpkgs-ci/upstream.md)；nixpkgs 对包和 commit 本身
的要求在 [`nixpkgs-ci/nixpkgs-conventions.md`](./nixpkgs-ci/nixpkgs-conventions.md)。动手之前
两个都读。

## 新增或修改软件包

1. 从 `upstream/nixos-unstable` 开始，只加 `pkgs/by-name/<shard>/<name>/`（`package.nix` 加
   辅助文件）。绝不要把已有的 nixpkgs 包换个名字拷过来。
2. 声明 `passthru.updateScript = nix-update-script { ... };`，否则机器人永远不会管这个包。
   `extraArgs` 只在 feed 需要时加：标签列表被非版本 tag 污染时用 `--version-regex`，
   跟 commit 时用 `--version=branch=<branch>`。

   **不要手工 bump 版本。** 带着 update script 推分支，让 `update.yml` 去做：机器人对它将要在
   其上构建的 `nixos-unstable` 跑 `nix-update`，只推它构建过的东西。在旧基线上本地算出来的
   哈希，等上游一动就可能对不上 —— cargo 更新会改变 vendor staging 的哈希，然后构建挂在一个
   没人碰过的值上。

   例外是同时改变了构建方式的 bump —— 新依赖、不同的构建系统、需要重新生成的 patch。机器人做
   不了这种编辑，所以手工改；这时哈希要在 CI 会用的基线上算（先 fetch `nixos-unstable` 并
   rebase 上去），不是在 checkout 碰巧所在的基线上算。
3. 三项都要验证：

   ```bash
   nix-instantiate --eval --strict --option allow-import-from-derivation false -A <pkg>.drvPath
   nix-build -A <pkg> --no-out-link
   nix-instantiate --eval --strict --raw -A <pkg>.cargoDeps.vendorStaging.outputHash  # Rust
   ```

4. **分支已经存在于 fork 之后**，才把它加进 `master` 上的 `nixpkgs-ci/branches.toml` ——
   `integrate` 会 fetch 表里的每个分支，缺一个就硬失败。一次 `nix-update` 会一起重写多个属性
   时，用 `[[branch.unit]]`。
5. 推分支，然后 `gh workflow run update.yml -R mtul0729/nixpkgs -f only=<branch>`。

推的时候不要碰远端配置：

```bash
git push --force-with-lease=refs/heads/<branch>:<old sha> \
  https://x-access-token:$(gh auth token)@github.com/mtul0729/nixpkgs.git <sha>:refs/heads/<branch>
```

### updateScript 细则

- CI 没有 `NIX_PATH`。`#!nix-shell -p ...` 的 shebang 会在脚本正文之前求值
  `import <nixpkgs>`，所以这类脚本需要在 shebang 里带 `-I nixpkgs=.`（见
  `pkgs/by-name/he/helix/update.sh` 和 `generate_grammars.py`）。`nix-update` 还会把 `--file`
  默认成 `<nixpkgs>`；显式传 `--file .`。
- 允许也建议加一条快路径：把钉住的 rev 和 `git ls-remote` 比一下，没变就在昂贵的部分之前退出。
  helix 就是这么做的；没有它，每小时都要为 prefetch 每个 grammar 付钱，最后只报一句
  `already at`。
- 改写 commit-ish 字段（`rev`，或 `src` 跟随的 `buildCommit`）的脚本，必须在调用 `nix-update`
  **之前**把它写进去：哈希是从 checkout 里的 `<pkg>.src` 重算的，事后才写的 commit 会让哈希
  指向上一个源。
- 默认 `nix-update-script` 消费的、基于 tag 的 `fetchFromGitHub`，在 CI 还跑 `nix-update`
  1.16.0 期间用 `rev = "v${version}"`，不要用 `tag = ...`。`tag` 的写法会把 `refs/tags/vX`
  暴露成 `rev`，1.16.0 拿它和 feed 的 `vX` 比较，于是每次空跑都当成变了。见
  `nixpkgs-ci/README.md`。

## 硬性禁止

- **不许 import-from-derivation。** `nix eval --option allow-import-from-derivation false`
  必须能产出 `.drvPath`。需要 IFD 的包会被 `nixpkgs-review` 静默丢掉（无警告，退出码 0），
  永远进不了缓存。常见原因是 `cargoLock.lockFile = "${finalAttrs.src}/..."`；用 `cargoHash`。
- **不许新增遮蔽上游的属性名。** 要改已有的包，就在分支上改它；机器人能看到这些，因为 update
  job 用 `--diff-filter=AM` 做 diff。不要加平行的 `<name>-git` 属性。
- **绝不手工推 `integration`**，也绝不用 `GITHUB_TOKEN` 推 `master` —— 那需要 `PUSH_TOKEN`。
- **绝不关掉检查来掩盖构建失败。** 包构建不了，就原样留着分支并报告。`doCheck = false` 是
  `pkg/*` 分支上有意为之的 fork 政策，见 `nixpkgs-ci/README.md` 的 *`pkg/` 分支上的测试*。
  PR 分支必须满足上游的测试要求。
- **绝不把 `pkg/*` 分支变成 PR 分支** —— 不原样推，也不 rebase 到 `upstream/master` 上再推。
  复制一份（见 *与上游打交道*）。
- **不要为了缩小闭包去覆盖依赖的构建选项。** 没有别的包消费的变体无法共享缓存好的 derivation，
  等于对这个依赖做一次完整的源码构建，每次依赖更新都重来，而且 Hydra 没有缓存的地方还得本地
  编译。~170 MiB 不值得为 siyuan 的 OCR 从源码构建 onnxruntime（NixOS/nixpkgs#576868）。
  默认配置能构建、能用就用默认；只有在它不行时才覆盖，并写明不覆盖会坏在哪。

## 改软件包的形态是最后手段

当一个包不适合流水线时，先修流水线这一侧。这个机器人是为 nixpkgs 惯例服务的，不是反过来：
为了让脚本能找到它而重排一个包，对 reviewer 和未来的你都是危险信号。

优先级：

1. **声明属性。** `[[branch]]` 表可以用 `attrs` 点名它的包，例如
   `attrs = ["aw-server-rust"]`；`[[branch.unit]]` 则点名一次 `nix-update` 一起重写的属性。
   列出分支拥有的每个属性：否则发现机制只看 diff 碰到的 `pkgs/by-name/*/*/package.nix` 路径，
   所以更新只写兄弟文件（`channels.json`）的分支必须在这里点名它的包。`pkgs/by-name/` 之外的
   包要能被看见，需要的就这些。unit 还带检查间隔（默认 `1h`）；它从不跳过每小时的 rebase 或
   构建。
2. **写 update script。** `passthru.updateScript = ./update.sh` 是文档给出的机制，用于
   “默认启发式改不对”的情形（见 `pkgs/README.md`，*Automatic package updates*）。共享的
   `sources` fetch 配基于路径的 `src` 正是这种情形：`nix-update` 能重写 `version`，但没有
   `outputHash` 可 bump，所以哈希得由脚本自己管。
3. **只有在结构本身站得住时才改结构。** 把已有的包搬进 `pkgs/by-name` 是可选的 ——
   `pkgs/by-name/README.md` 说它是选择接入 automerge 的一种方式，并指出带自定义参数的
   `all-packages.nix` 里的 `callPackage` 定义不能删。“否则我的机器人看不见”不是理由，而从
   `all-packages.nix` 删掉属性可能弄坏 `.override`。

动一个包的布局之前，先读 `pkgs/README.md`（*Automatic package updates*）和
`pkgs/by-name/README.md`。一项改动如果在上游 PR 里难以自圆其说，那它多半也不该出现在 fork 里。

## 本地环境

- 仓库很大（几个 GB 的 packfile），全历史遍历很慢。**给每条 git 命令加 `timeout`**，
  `git log` 要带范围或 `-n`，不要盲目地对 `git log --all` 反复迭代。
- **克隆是 partial 的，但 commit 历史是完整的。** 两个 remote 都是 promisor remote，带
  `partialclonefilter = blob:none`，所以 blob 按需取，`git show`、`git checkout` 或需要新
  tree 的 rebase 都要走网络。旧的 `.git/shallow`（过去 `--depth=1` fetch 留下的 11.8k 个
  边界）已在 2026-11-12 移除：有那些边界时，每次 fetch 都要发送完整列表，GitHub 花几分钟算
  pack，看起来像卡死。保持现状 —— `test ! -e .git/shallow` 和
  `git rev-list --max-parents=0 <rev>` 现在都能成功。绝不要加 `--depth=1`：切口会留下一个新的
  浅根，之后的普通 fetch 不会移除它，只有 `--unshallow` 能撤销。
- `.git/config` 限制了 fetch：`upstream` 只映射 `nixos-unstable`
  （`remote.upstream.fetch = +refs/heads/nixos-unstable:refs/remotes/upstream/nixos-unstable`），
  否则普通的 `git fetch --all` 会拉下约 290 个上游分支。本地配置用 `git config --local` 设，
  绝不手改 `.git/config`。
- **构建属于 CI；不要在本地编译。** `nixpkgs-ci` 构建分支声明的每个属性，并把结果放进
  `mtul.cachix.org`，所以本地工作是求值，不是构建。某个 store path 本应已经存在的地方，
  `nix-build … --max-jobs 0` 能证明它：它会 substitute 或者失败，而不是悄悄开始本地构建。
  路径不存在就触发 workflow —— 不要退回去编译。
- 上游 `master` 不参与流水线：一切都基于 `nixos-unstable`。只有准备上游 PR 时，才 fetch 或
  diff 它，用来确认改动是否已经落地。
- 不要 clone 仓库。确实需要工作树就用 `git worktree add`，用完 `git worktree remove` ——
  遗留的 worktree 会出现在 `git worktree list` 里，并让分支看起来还活着。

## 使用 git

分支、commit 和推送都用普通 git。几条约定保证形状正确：

- **先想清楚范围，再找 sha。** `upstream/nixos-unstable..pkg/<name>` 表示“这个分支在它的
  base 之上加了什么”，fetch 之后仍然成立；抄下来的 commit id（如 `09063bd1`）是冻结的位置，
  会过期。
- **推送。** 新分支用显式 refspec 推，保留本地名字：
  `git push origin HEAD:refs/heads/pkg/<name>`。rebase 之后更新已有分支，用
  `--force-with-lease=refs/heads/<name>:<old sha>`，绝不用裸 `--force`。分支在远端存在而
  本地没有，先 `git fetch origin <branch>`。
- **rebase 到新 base。** `git rebase --onto upstream/nixos-unstable <old base> pkg/<name>`，
  或者分支本来就基于该尖端时直接 `git rebase upstream/nixos-unstable`。尖端已经作为 PR 发布
  过的分支，绝不在不用上面的 force-with-lease 形式的情况下 rebase。
- **查语法，不要背。** `git help <command>` 才是权威。

## 验证一次运行

要构建不在 `branches.toml` 里的分支 —— 试一个 patch、评估一个 PR、检查一次 rebase —— 把它推到
fork 并跑 `build-branch`。它按原样构建分支，把结果缓存进 `mtul`，从不喂给 `integration`：

```bash
gh workflow run build-branch.yml -R mtul0729/nixpkgs \
  -f branch=test/<pkg>-<topic> -f attrs='<pkg> <pkg>.passthru.server'
```

不给 `attrs` 时，它构建分支自 merge base 以来新增或修改的 by-name 包。这不替代登记包分支：
只有 `update` 会移动包版本和它的基线。

```bash
gh run list -R mtul0729/nixpkgs --limit 5
gh run view <id> -R mtul0729/nixpkgs --log --job=<job id>
```

在 `update` 里找 `branches: ...`、`updatable: [...]`，以及 `<pkg>: already at <version>`、
`更新单元 ... 未到检查时间`、`pushed <pkg>: <old> -> <new>`；只有构建并推送成功的 leg 才会
移动分支。`already at` 不会推一个刷新过的基线，除非基线冲突被自动消解；那个 candidate 会被
构建并推送，日志是 `<branch>: 基线冲突已自动消解，构建后推送`。`updatable` 里有几百项，
说明违反了上面的分支-base 规则 —— 停下来修分支。
`ci-failed/<branch>/<pkg>/<content-hash>` tag 是退避记录。哈希覆盖包版本和它的定义目录相对
上游的有效 diff，不覆盖基线树，也不覆盖兄弟包的改动，所以新的 `nixos-unstable` commit 或另一个
包更新都不会绕过人的决定。要重试同一个 candidate，得删掉那个确切的 tag：

```bash
git push <fork> :refs/tags/ci-failed/<branch>/<pkg>/<content-hash>
```

在 `integrate` 里，`will build: ...` 列出合并后的分支携带的属性 —— 不在列表里的包从未被检查。
绿色的 run 不证明可替代：去 `mtul.cachix.org` 对比 store path 的 `.narinfo`。

## 关于本文件

上游的 `.gitignore` 忽略 `/AGENTS.md`。忽略规则不影响已跟踪的文件，所以这个文件正常 commit；
不要为它修改 `.gitignore`，如果哪天要从头重建这个文件，用 `git add -f AGENTS.md` 加进去。
