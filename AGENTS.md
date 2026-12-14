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

文档已经覆盖的情形直接照文档做。怀疑一个工具做不到某件事时，先把“做不到”当成待验证的假设：
查文档里有没有现成机制，再读该版本的 `--help` 或源码确认实际限制。确认之后才围绕它设计变通
方案；不要凭猜测改结构。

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

流水线里只有三个会流动的对象：`nixos-unstable` 是基准，`pkg/<name>` 是经过构建验证的一份包变更，
`integration` 是消费者实际引用的发布树。`master` 只承载生成和验证它们的 CI，不参与任何
derivation。下面的规则都从这份分工，以及“缓存以 derivation 为键”推出来。

- **缓存以 derivation 为键。** 版本号相同不等于同一个构建：输入、基线或依赖任何一项变了都会
  产生新 derivation。缓存按 derivation 寻址，所以流水线和消费者都基于 `nixos-unstable`，才能
  直接命中官方二进制缓存；fork 私有的依赖变体则会生成没有别人缓存的 derivation，依赖每次更新
  都得重编，消费者也只能本地编译。默认配置能构建、能用就用默认；只有它确实不行时才覆盖，并
  写明不覆盖会坏在哪。
  约 170 MiB 不值得为 siyuan 的 OCR 从源码构建 onnxruntime（NixOS/nixpkgs#576868）。
- **`master` 是 CI 的载体，不是发布物。** 它只放 CI 文件和文档，不放软件包代码，也不进入消费者
  闭包；它可以有多条 commit，始终基于当前的 `nixos-unstable`，CI 每小时重建一次。正常追加
  commit，不要靠 amend 维持单条。
- **同一份源派生出的属性一起变，所以一条 topic 分支一份源。** 同一个 `package.nix`、同一个
  目录里的 `callPackage`、同一个上游 tarball 派生出来的属性都放同一条分支，分支内部再按
  `[[branch.unit]]` 拆更新单元。`activitywatch` 一条带 6 个属性，`siyuan` 一条带
  `siyuan`、`siyuan-server`、`siyuan-preview` 三个、两个 unit。不同源的包塞成一条会让一次
  源更新带着无关包移动；同源的属性拆开则会漏掉必须一起验证、一起移动的兄弟。
- **topic 分支从流水线基线 `nixos-unstable` 长出来，不从 `master` 长出来。** 它不必跟在上游
  尖端：`update` 会基于那一次运行取到的 unstable 造一个私有 candidate，只有包真的变了才推。
  发布时 `integrate` 把每个分支压成一条生成的 commit；它从不重写 topic 分支自己的历史。
- **`ci-failed` 记录一个 candidate 的失败决定，不是自动重试队列。** tag 的哈希覆盖包版本和
  定义目录相对上游的有效 diff，不覆盖基线树或兄弟包；换一个 upstream commit 或更新另一个包
  因此不会让决定失效。人要决定改包、换基线，还是删 tag。分支基线只在两种情况下自动移动：
  包更新成功，或者 rebase 冲突是上游 bump 了同一个包 —— 上游只动了
  `version`/`hash`/`rev`/`tag` 这类行，分支尖端更新，并且生成的 candidate 能构建。其他任何
  基线冲突都是人的决定。
- **`integration` 是 `integrate` 生成的发布分支，也是消费者唯一钉的分支。** 它把
  `nixos-unstable` 与 `branches.toml` 里每个 topic 分支的有效 diff 合成一棵树，每个分支压成
  一条 commit。被发布的 rev 必须已经在缓存里，因此 `integrate` 只在它携带的每个属性都构建成功
  后才推进它；失败时停在最后一个构建成功的 rev，下一个小时再试。手工推它会绕过这个顺序，让
  消费者去本地编译缓存还没填满的 rev。
- **fork 自己的流水线文件与上游分开。** `master` 每小时 rebase 到 upstream，fork 的 CI 和文档
  放 `nixpkgs-ci/`，不改上游的 `ci/`；上游 workflow 不按 topic 分支的形状运行，保持
  `disabled_manually`，唯一启用的是 `nixpkgs-ci` 这一套。

## 在 master 上工作

`master` 承载 CI、文档和给 agent 用的工作流，是 agent 的工作分支。你所在的 checkout 应是
`master`；`pkg/*` 的工作用独立 worktree。`master` 的改动就在这里做、commit、push。开始前
先把 `master` 对齐到远端 —— CI 每小时 rebase 并 force-push，本地历史会分叉，`git pull` 和
`--ff-only` 都不成立。用 rebase：未推送的 commit 被重放到远端尖端，已经随 CI 的 rebase
合进去的会被跳过，所以没有东西会丢：

```bash
git fetch origin master
git rebase origin/master
```

有未提交的改动时先 commit 或 stash，rebase 不会替你收尾。

`master` 的职责是承载 CI workflow、`branches.toml` 和这份文档。没有人消费它的 commit：
`integration` 是 `nixos-unstable` 加上各个 topic 分支构建出来的，那些分支并不从 `master`
长出来。

那次推送是 fast-forward：不加 `--force`，不重写更早的 commit。CI 每小时把整个栈 rebase 到
当前的 `nixos-unstable` 上并 force-push 结果，所以推送被拒时先
`git fetch origin master && git rebase origin/master` 再推。

推回 `master` 的自动化必须用 `PUSH_TOKEN`：这一栈提交带着 `.github/workflows/`，而
`GITHUB_TOKEN` 没有 `workflow` scope，遇到 workflow 改动会被 GitHub 拒绝。

不要为了只留一条 commit 而把历史压平，也不要 amend 已发布的 commit。`nixpkgs-ci/` 和这个
文件里每条规则都值得单独一条 commit；压平会丢掉“为什么”，重写远端 commit 意味着 force-push，
而它已经让我们吃过 stale-lease 失败和丢掉一个上午的亏。

## 分支卫生

机器人按 `nixos-unstable` 到分支尖端的 diff 决定一个分支携带什么，所以往 topic 分支推任何东西
之前，先看它会看到什么：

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

上游 PR 和 fork 的 CI 需要不同的 base：`pkg/*` 从 `nixos-unstable` 长出，供 `update`、
`build-branch` 和 `integrate` 使用；上游 PR 从 `upstream/master` 长出。一个分支不可能同时服务
两者，所以不把 `pkg/*` 推成 PR，也不把它 rebase 到 `upstream/master`；复制一份再换基。

## 新增或修改软件包

1. 新包从 `upstream/nixos-unstable` 开始，只加 `pkgs/by-name/<shard>/<name>/`（`package.nix` 加
   辅助文件）。已有包要改就在分支上改它原来的文件：换个名字拷一份会制造平行属性，
   `<name>-git` 之类的属性还会直接遮蔽上游；update job 通过包目录 diff 发现变更，平行副本
   也会让同一份源和它的更新出现两个地方。
2. 更新机器人靠 `passthru.updateScript` 找源和更新，而且只推先在本次运行将使用的
   `nixos-unstable` 上构建过的版本，所以声明
   `passthru.updateScript = nix-update-script { ... };`。`extraArgs` 只在 feed 需要时加：标签
   列表被非版本 tag 污染时用 `--version-regex`，跟 commit 时用 `--version=branch=<branch>`。

   由此不要手工 bump 版本：在旧基线上算出的哈希可能和新 unstable 对不上 —— cargo 更新会改变
   vendor staging 的哈希，然后构建挂在一个没人碰过的值上。带着 update script 推分支，让
   `update.yml` 做。只有同时改变了构建方式的 bump —— 新依赖、不同的构建系统、需要重新生成的
   patch —— 机器人才做不了；这时手工改，并先 fetch、rebase 到 `nixos-unstable`，在 CI 会用的
   基线上算哈希。
3. 求值、构建和（Rust）更新所需的哈希都要验证：

   ```bash
   nix-instantiate --eval --strict --option allow-import-from-derivation false -A <pkg>.drvPath
   nix-build -A <pkg> --no-out-link
   nix-instantiate --eval --strict --raw -A <pkg>.cargoDeps.vendorStaging.outputHash  # Rust
   ```

   第一条是流水线的硬条件：`nixpkgs-review` 在关闭 IFD 求值时会静默丢掉需要 IFD 的属性
   （无警告，退出码 0），所以它永远不会进缓存。常见原因是从 `src` 里读 lockfile
   （`cargoLock.lockFile = "${finalAttrs.src}/..."`）；用 `cargoHash` 这类固定输出。

   `pkg/*` 上的 `doCheck = false` 是 fork 有意选择的测试边界：这些分支只负责产出 fork 和缓存
   能用的包，上游测试常需要沙箱没有的桌面或宿主能力。它不许可掩盖构建失败 —— derivation、
   IFD、安装内容和可运行程序仍必须过。构建失败就保留分支并报告，不关检查让它变绿；为上游 PR
   准备的测试则在单独 PR 分支按上游要求跑，见 `nixpkgs-ci/ci.md` 的 *`pkg/` 分支上的测试*。
4. `integrate` 会 fetch `branches.toml` 里的每个分支，缺一个就硬失败，所以分支先存在于 fork，
   再加进 `master` 上的 `nixpkgs-ci/branches.toml`。一次 `nix-update` 会一起重写多个属性时，
   用 `[[branch.unit]]`。
5. 推分支，然后 `gh workflow run update.yml -R mtul0729/nixpkgs -f only=<branch>`。

推送不改 remote 配置：token 只放在这一次命令的 URL 里，不写进各 worktree 共享的
`.git/config`：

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
  `nixpkgs-ci/ci.md` 的 *update*。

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
- **构建交给 CI，结果才进入缓存。** `nixpkgs-ci` 构建分支声明的每个属性，并把结果放进
  `mtul.cachix.org`，所以本地工作是求值和确认结果已在缓存里。某个 store path 本应已经存在的
  地方，`nix-build … --max-jobs 0` 会 substitute 或者失败，而不会悄悄开始本地构建；路径不存在
  就触发 workflow，不在这里编译。
- 上游 `master` 不参与流水线：一切都基于 `nixos-unstable`。只有准备上游 PR 时，才 fetch 或
  diff 它，用来确认改动是否已经落地。
- 仓库有 4 GB 历史，克隆会把它再复制一份；第二个工作副本用 `git worktree add`，它共享对象库。

## 使用 git

分支、commit 和推送都用普通 git。几条约定保证形状正确：

- **先想清楚范围，再找 sha。** `upstream/nixos-unstable..pkg/<name>` 表示“这个分支在它的
  base 之上加了什么”，fetch 之后仍然成立；抄下来的 commit id（如 `09063bd1`）是冻结的位置，
  会过期。
- **推送要限定在你看过的远端状态上。** 新分支用显式 refspec 推，保留本地名字：
  `git push origin HEAD:refs/heads/pkg/<name>`。rebase 之后更新已有分支时，机器人可能已经移动
  过尖端；`--force-with-lease=refs/heads/<name>:<old sha>` 只覆盖你 fetch 并检查过的那个旧值，
  裸 `--force` 会丢掉你看不见的更新。分支在远端存在而本地没有，先
  `git fetch origin <branch>`。
- **rebase 到新 base。** `git rebase --onto upstream/nixos-unstable <old base> pkg/<name>`，
  或者分支本来就基于该尖端时直接 `git rebase upstream/nixos-unstable`。尖端已经对应一个已发布
  的 PR commit 时，rebase 会改写远端历史；推送时用上面的 force-with-lease 形式，让本地旧 sha
  与远端尖端核对。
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

分支类别的示意图在 `nixpkgs-ci/README.md` 的 *分支* 一节（源文件
`nixpkgs-ci/branch-topology.svg`）：只画类别和关系，不写具体分支名，所以分支增减时不用改它。

上游的 `.gitignore` 忽略 `/AGENTS.md`。忽略规则不影响已跟踪的文件，所以这个文件正常 commit；
不要为它修改 `.gitignore`，如果哪天要从头重建这个文件，用 `git add -f AGENTS.md` 加进去。
