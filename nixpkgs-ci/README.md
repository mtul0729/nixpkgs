# mtul0729/nixpkgs 这个 fork

这个 fork 首先是我自己维护的软件包的家，其次才是上游 PR 的暂存区。这里的一个分支是长期资产，
不是 PR 合并后就可以消失的东西。

## 形态

`master` 始终基于上游 `nixos-unstable`，只放 CI 文件和文档 —— 绝不放软件包代码。它可以有多条
commit；CI 每小时把整个栈 rebase 到当前的 `nixos-unstable` 上。它只包含：

- `.github/workflows/{ci-check,update,integrate,build-branch}.yml` —— 仅有的启用中的
  workflow；上游的每个 workflow 都已手工禁用
- `nixpkgs-ci/` —— 分支列表和本文档

每条 topic 分支对应一份源（一个 `package.nix`、一个目录的 `callPackage`，或一个上游 tarball），
由它派生的属性都在这条分支上；边界不是包数，见 `AGENTS.md` 的 *不变量*。分支从上游
`nixos-unstable` 切出，只新增或修改 `pkgs/by-name/<shard>/<name>/`。`integration` 由 CI 生成：
上游 `nixos-unstable`，加上每个 topic 分支的有效 diff，各自压成一条生成的 commit。消费者只取一个输入
`github:mtul0729/nixpkgs/integration`，所以缓存命中是按 derivation 算的，新增一个包也不需要
重新接线。分支只在它携带的每个属性都构建成功之后前进，所以一个 pin 永远指向缓存里已有的 rev。
pin 是构建句柄而不是版本号：它把系统固定在一个快照上，直到下一次 `nix flake update`，而分支
重新生成之后那个 rev 不再属于任何 ref —— 它既不是归档，也不是兼容性目标。

这里的一切都基于上游 `nixos-unstable`，而不是 `master`。消费这个 fork 的系统跑的是 unstable，
所以 `integration` 和官方二进制缓存构建时所用的 commit 是同一个；基于 `master` 会为相同的
版本产生第二套 derivation，并且错过每一条缓存。

`nixpkgs-ci/branches.toml` 是“哪些分支携带软件包”的唯一事实来源。新增分支就是改这个文件；
CI 不读别的。TOML 由 [`branches.py`](branches.py) 读取，`ci-check`、`update` 和 `integrate`
都调用它，所以格式只有一处定义，而不是每个消费者一套 `grep`/`sed` 管道。

## 模型

六个对象，五条不变量。workflow 实现这些不变量；某一步看起来奇怪时，先弄清它在服务哪一条，
再动它。

| 对象 | 由谁写 | 含义 |
| --- | --- | --- |
| `nixos-unstable` | 上游 | 每个 derivation 求值所基于的基线 |
| `pkg/<name>` | 人 + `update` | 一个声明：这个包，在基线上构建过 |
| candidate | 一次 `update` leg | 该分支 rebase 到本次运行的 `nixos-unstable` 上，携带一个更新单元；构建成功前不可见 |
| 更新单元 | `update` | 一次 `nix-update` 实际改到的每个属性；作为一个整体构建、commit、推送 |
| `integration` | 只有 `integrate` | unstable 加上每个分支压进来的内容；发布出去的 derivation 集合 |
| 消费者的 `flake.lock` | 消费者 | 一个构建句柄：一个 rev，因此一个闭包 |

1. **分支尖端是构建过的。** 一个在 `pkg/*` 分支上可达的 commit，它的整个单元都在验证时所用的
   基线上构建过。不存在只有 `integrate` 编译过的 commit。
2. **单元由求值决定。** 共享同一个定义的属性按求值器报告的改动来分组 —— `drvPath` 或
   `version` —— 绝不按目录或 `updateScript` 路径。`siyuan` 和 `siyuan-preview` 两者都共享，
   却轮换不同的 channel，按路径会合并必须分开的包。
3. **缓存以 derivation 为键。** 版本号不是键。版本、哈希、依赖或基线 commit 任何一个变了都会
   产生新条目。这就是基线选 `nixos-unstable` 而不是 `master` 的原因，也是为什么 `integrate`
   之后重建是缓存未命中，而不是错误。
4. **`integration` 是生成的。** 没有人推它。它固定的形状 —— 上游加上每个分支一条压平的
   commit —— 让分支之外的每个 derivation 与上游完全相同，所以 `cache.nixos.org` 对系统其余
   部分仍然有效。
5. **一个 pin 指向绿色的 `integration` rev。** `integrate` 只在它携带的每个属性都构建成功之后
   才推分支，所以跟随这个分支永远不会落到一个缓存还在填的 rev 上。移动 `flake.lock` 仍然是
   部署决定；只是它永远不会跳进一棵构建了一半的树。

违反不变量 1 就是 2026-11-15 `just switch` 在本地编译 `magpie` 的原因：`magpie` 和
`magpie-cli` 读同一行 `version`，所以一次更新一个属性时先构建了 4251，随后又被改写成 4252；
尖端携带了一个从未构建过的 `magpie`，只有 `integrate` 编译过它。不变量 2 解释了为什么修法是
比较 derivation，而不是扫目录。

## 分支

![分支类别示意：pkg/* 一条分支一份源，integration 按 branches.toml 的顺序压平](branch-topology.svg)

| 分支 | 由谁写 | 内容 |
| --- | --- | --- |
| `master` | 人 + CI | workflow、本文档、`AGENTS.md` 和 `branches.toml` —— 没有软件包代码。CI 每小时把这一条 commit 重写到当前的 `nixos-unstable` 上 |
| `integration` | 只有 CI | 生成：`nixos-unstable` 加上下面每个分支各压成一条 commit；只在其属性构建成功后前进。绝不手工编辑或推送；消费者钉 `github:mtul0729/nixpkgs/integration` |
| `pkg/magpie` | 人 + update 机器人 | Go/Wails 模型切换器，按 `vX.Y.Z` release tag 跟踪。同时删掉上游为已移除同名包保留的 throw 别名 |
| `pkg/dashbeam` | 人 + update 机器人 | Tauri 2 + pnpm 文件传输工具 |
| `pkg/helix` | 人 + update 机器人 | 新增 `helix-master`，一个单独跟踪上游 master 的包。nixpkgs 的 `helix` / `helix-unwrapped` 保持不动 |
| `pkg/activitywatch` | 人 + update 机器人 | 0.14.1 的 aw-server-rust、aw-client-rust 和 aw-webui，用自定义 update script 就地构建；打包里的 Python 组件留在 0.13.2 |
| `pkg/siyuan` | 人 + update 机器人 | nixpkgs 自己的 `siyuan`，对齐 siyuan-nix 的配方：Electron 44、pandoc 去重成 store 符号链接、内置 OCR 资源离线获取。另外提供 `siyuan-server`，复用 kernel 并在没有 Electron 的情况下构建静态 web 资源，以及一个 `services.siyuan` NixOS 模块。上游一改 OCR 模型，`ocr-assets.json` 就必须手工重新生成 |
| `pkg/sherpa-onnx` | 人 + update 机器人 | nixpkgs 的 `sherpa-onnx`，版本 2.0.3，外加一个 `update.sh`，重新生成 `nix-update` 改不了的 CMake FetchContent 归档列表。版本 bump 是上游 PR #594460；脚本作为它自己的 PR 跟进 |
| `pkg/noop` | 人 + update 机器人 | 运行 AI 编码 agent 团队的桌面客户端；用 NSH 工具链（`longbridge/nsh`）从源码构建，commit 与上游 release workflow 钉的一致 |

### `branches.toml`

这个文件是“哪些分支携带软件包”的唯一事实来源，一个 `[[branch]]` 表就是一个分支：

```toml
[[branch]]
name = "pkg/siyuan"         # 分支名
attrs = ["siyuan-preview"]  # 补 by-name 路径 diff 看不见的属性

[[branch.unit]]
attrs = ["siyuan", "siyuan-server"]
interval = "6h"
```

- 数组顺序有意义：`integrate` 按这个顺序叠加，后面的分支可以依赖前面的。
- `attrs` 是补充，不是替代：`pkgs/by-name/` 里的包按目录名自动识别，只有
  `all-packages.nix` 里的同源属性需要点名。
- `update = false` 关掉 `nix-update`，但仍会 rebase、求值、参与 `integration`。
- 更新单元、间隔和属性不能重复的规则见下面的 *更新频率*。

一个包的工作从 `nixpkgs-ci/notes/` 开始，一行一个文件。每条笔记是那一行的入口：分支携带什么、
已经试过什么、下一步是什么。

| 笔记 | 什么时候读 |
| --- | --- |
| [`notes/sherpa-onnx.md`](notes/sherpa-onnx.md) | 动 `pkg/sherpa-onnx`、它的上游 PR，或 CMake FetchContent 归档列表时 |
| [`notes/siyuan.md`](notes/siyuan.md) | 动 `pkg/siyuan`、桌面/服务端拆分，或 OCR 资源时 |
| [`notes/audacious-gtk.md`](notes/audacious-gtk.md) | 重新捡起 GTK 后端的工作时 |

`pkg/helix` 是有意做成增量的。nixpkgs 的 `steelix` 复用 `helix.defaultGrammarsOverlay`，
它本身也基于 `helix-unwrapped` 构建。在这个 fork 里改这两个包中的任何一个，都会改变 `steelix`
的 derivation，丢掉它的二进制缓存命中。所以分支把 `helix-master` 作为自己的属性携带，不遮蔽
上游的包。

上游 `master` 不参与这条流水线：分支从 `nixos-unstable` 切出，每个 job 都基于它。看上游
`master` 唯一剩下的理由，是准备给 nixpkgs 的 pull request 时，确认某项改动是否已经落地。

## CI

四个 workflow，各一个 job：

| workflow | 触发 | 做什么 |
| --- | --- | --- |
| `ci-check` | 推送到 `master`，且碰到 `nixpkgs-ci/**` 或 `.github/workflows/**` | 解析每个 workflow 的 YAML，校验 `branches.toml`，并检查每个分支都存在于 fork |
| `update` | 每小时 `:13`，手动（`only`、`verify_only`） | 每个分支：`nix-update`（除非禁用）、IFD 检查、构建，然后才推分支 |
| `integrate` | `update` 结束后，手动 | 把每个分支压到当前的 `nixos-unstable` 上，构建分支携带的属性，然后推 `integration` |
| `build-branch` | 手动（`branch`、`attrs`、`push_to_cache`） | 构建一个分支的属性，而不把它列进 `branches.toml` —— 用于评估 PR 或试 patch |

只改文档的一次 `master` 推送只花 `ci-check`（约 15 秒），别的什么都不花。

### update

每个分支一条 matrix leg。一条 leg 造一个私有的 `bot` candidate，并在同一个 worktree 里做
**rebase → 升级 → 验证 → 推送**，所以分支永远不会收到一条没构建过的 commit：

1. fetch 分支和当前的 `nixos-unstable`，找它们的 merge base，把 candidate rebase 到上游尖端。
   merge base 同时也是识别分支携带哪些包的依据；
2. `nix-update -u <pkg> --format` —— 包通过声明 `passthru.updateScript` 来选择加入。
   `--format` 从 `PATH` 调 `nixfmt`，而 `nix-update` 不会自带它，所以 job 会在旁边装
   `nixfmt-rs`。`nix-update` 用一次不重试的请求取 release feed，所以一个 502 或断连就直接
   让 leg 失败；这一步会重试三次，间隔十秒，每次重置回更新前的树，因为一次失败的运行可能已经
   改写了 `package.nix`。只有这一步重试 —— 下面的构建是确定性的，重试它只会烧 CI 时间并掩盖
   真正的失败。`update = false` 的分支跳过这一步；
3. 重新求值分支携带的每个属性，把 `drvPath` 变了的那些，加上被更新的那个，当成一个单元。
   两个名字可以读同一个定义：`magpie-cli` 是 `magpie.override { withGui = false; }`，
   `siyuan-server` 继承 `siyuan` 的 update script 写下的稳定 channel pin。一次更新一个这样的
   名字会让尖端变成没构建过的 —— 前一条 leg 构建的版本被下一次 `nix-update` 改写，只有
   `integrate` 编译了结果。分组不能来自包目录或 `updateScript` 路径：`siyuan` 和
   `siyuan-preview` 两者都共享，却轮换不同的 channel，所以决定的是 derivation；
4. 对单元里的每个属性跑
   `nix-instantiate --option allow-import-from-derivation false -A <pkg>.drvPath`，
   和 `pkgs/README.md` 要求的是同一个 IFD 检查；
5. 在 `cachix watch-exec mtul` 里对整个单元跑一次
   `nix-build -A <a> -A <b>`，让每个结果都进缓存；
6. 只有到这时才 `git commit`（一个单元一条 commit），并 force-with-lease 推 candidate。

#### 更新频率

更新按**更新单元**调度：一次 `nix-update` 一起重写的那些属性。顶层 `attrs` 条目自己就是一个
单元；`[[branch.unit]]` 表把共享同一个定义的属性分组，并给整组一个间隔：

```toml
[[branch]]
name = "pkg/siyuan"
attrs = ["siyuan-preview"]

[[branch.unit]]
attrs = ["siyuan", "siyuan-server"]
interval = "6h"
```

`interval` 默认 `1h`，所以不写间隔的单元就是每小时跑。其他可接受的值是 `2h`、`3h`、`4h`、
`6h`、`8h`、`12h`、`daily`（UTC 00:13）和 `weekly`（周日 UTC 00:13）。时间槽固定在 UTC
时钟上，不是从上一次检查起算：`6h` 指 00:13、06:13、12:13 和 18:13，一次被拖到别的 UTC 小时
的运行按那个小时算。单独一个属性要有自己的节奏，就是一个单成员的 `[[branch.unit]]`；顶层
`attrs` 只是每小时默认值的简写。

调度边界是单元，不是属性。`siyuan` 和 `siyuan-server` 读同一个稳定 channel pin，
`magpie`/`magpie-cli` 读同一个 `version`；这两对在 `branches.toml` 里各是一个
`[[branch.unit]]`。`siyuan-preview` 轮换不同的 channel，所以它留在 `attrs` 里作为单独的每小时
单元。`[[branch.unit]]` 必须列出这次更新会重写的每个属性，包括 by-name 发现本来也能找到的那些：
不属于任何单元的属性自成一个每小时单元，而给一对中的一半限流会让每小时的那一半把另一半一起
拖着走。`branches.py validate` 会拒绝出现两次的属性，因为一个定义有两个间隔没有意义。

闸门只作用于 `nix-update`。rebase 到当前的 `nixos-unstable`、求值以及自动的基线冲突消解仍然
每小时发生，因为 `integrate` 要合并这些分支，而一个不再跟随基线的分支会在那里被跳过。跳过或
失败的时间槽在下一个槽重试，不是在下一个每小时运行重试，所以 `daily` 可以让一个包落后一天
—— 那正是设置它的目的。

目的就是打 patch、而不是跟踪 release 的分支，可以把更新器整个关掉：

```toml
[[branch]]
name = "pkg/zellij"
update = false
```

这样每次运行都跳过 `nix-update`，包括手动 `workflow_dispatch`，但仍然 rebase 分支、求值、
消解基线冲突。分支仍留在 `branches.toml` 和 `integration` 里；`verify_only` 仍然是只重建、
不更新的方式。需要一次有意的版本 bump 时，临时删掉这一行。

间隔限制的是更新*什么时候开始*，不是单元里有什么。如果每小时单元的 `nix-update` 重写了一个
被限流单元里的属性，那个属性仍然随整组构建并发布，这正是按 derivation 分组的要求。
`workflow_dispatch` 忽略调度表，所以手动运行总是检查每个选中的属性；`verify_only` 因此不受
影响。

队列是按分支排的，不是按 workflow。一条 leg 可以跑一个多小时 —— 一个大 Rust 包的新版本要在
runner 上从源码编译，而且还没有任何二进制缓存有它 —— 一个 workflow 级的组会把其他所有包的
每小时更新压在那条 leg 后面。同一分支的 leg 仍然一次一条，两个到达同一分支的运行由
force-with-lease 推送隔开。

matrix 恢复一份共享的 `.git` 缓存，里面是完整的上游历史，不是 `blob:none` partial clone。
检出 partial clone 时，即使没有任何包变化，每条 leg 也要为大约五万个文件取 blob；完整的缓存
让 checkout 变成本地操作，每小时 fetch 只剩下新的上游 blob。缓存键包含 UTC 日期，因为
`actions/cache` 的键不可变：静态键会永远停在第一次保存的状态，之后每次运行都要重放其后的
改动。`restore-keys` 把前一天的结果带过来，所以一天里只有第一条 leg 会上传新的完整缓存。
`update` workflow 是唯一的写入者；`integrate` 和 `build-branch` 只恢复它，因为它们带过滤的
fetch 不能把完整缓存又变回 partial。2026-11-13 实测：恢复完整缓存约 28 秒（3.2 GB，约
200 MB/s，外带解包），之后 fetch、checkout 和求值约 10 秒完成；冷缓存在这些步骤上要花大约
8 分钟，所以 UTC 日期翻过之后的第一条 leg 是慢的那条，不是卡死。

实测的 runner 有 145 GB 根盘（空闲 109 GB），但只有 16 GB 内存和 3 GB swap。大 Rust 包在
链接 1161 个 crate 时内存可能冲顶：冲顶时托管 runner 被回收，日志以
`The runner has received a shutdown signal`（退出码 143）结束，而不是 Nix 报错。所以
`update` 的每条 leg 以及 `build-branch`，都在安装 Nix 之前加一个 8 GB 的 swapfile：峰值属于
这个包，不属于碰巧构建它的那个 workflow。

并行度不是它看起来的那根杠杆。2026-11-13 实测：把 leg 限到 `--cores 3`，编译时常驻内存在
3-6 GB，从未碰 swap，因为尖峰来自最后的链接，那是单个进程，`-j` 摊不开。限核只让 leg 变慢，
所以构建重新用满所有核，由 swapfile 吸收链接。每十秒一行 `[resmon]` 记录内存、swap、最大的
常驻进程和空闲空间。链接持续一两分钟，所以每分钟一次的采样正好跨过去，而进程列能把链接器尖峰
和编译阶段区分开。

那些行只活在 step 日志里，而 runner 被回收后 GitHub 没有日志可传：连续三条 codex leg 失败时
只有 `BlobNotFound`，别的什么都没有。所以探针把证据留在 VM 之外。每十秒追加一个样本 ——
内存、swap、负载、三个最大的进程、空闲空间，以及构建输出的最后一行 —— 每个样本都推到
`ci-probe/<run-id>/<branch>`，连同那段输出的最后 50 行。
`nix-build --log-format bar-with-logs` 是让那些行实时出现的原因：没有它，旧版 Nix 只在构建
结束时打印日志，探针整条 leg 看到的都是空的 `build=`。（不能用 `nix-build -L`：Nix 2.35 会
拒绝它。）构建开始和它的退出状态也会立刻推送，不等下一个 tick。ref 带 run id，因为每次运行都
从空仓库开始：共享 ref 会在下一次运行一开始就被 force-push 覆盖，一次死掉的运行的证据就是
这样消失的。run id 放在前面，是因为 Git 把 ref 当路径存：旧的扁平 `ci-probe/<branch>` 会让
`ci-probe/<branch>/<run-id>` 无法创建，推送以 `cannot lock ref` 失败。每次运行中，死掉的 leg
在它的分支被删掉之前都保持可读。`nix-daemon` cgroup 峰值、`systemd-oomd` 的状态和 journal，
以及任何内核 OOM 行，都改为每分钟重新采样，而不是只在 `EXIT` trap 里采 —— 被回收的 VM 永远
到不了那个 trap。同一个样本读单元的 `memory.events` 和 `memory.swap.events` —— `oom_kill`
计数大于零就是“是否撞到上限”的直接答案 —— 还读 `memory.pressure`，它的 `full avg` 显示没撞
上限时随之而来的停顿。这些分支是一次性证据，问题回答完就用
`git push origin :refs/heads/ci-probe/<run-id>/<branch>` 删掉。每次运行的 `plan` job 会清理
所有属于成功运行的 `ci-probe/` 分支 —— 跑完的运行没有东西可诊断了 —— 以及所有运行超过 72 小时
的分支。失败、取消或仍在运行的运行，才是探针存在的理由，所以它的证据保持可读三天而不会无限
堆积；同一次清扫也移除旧的扁平 `ci-probe/<branch>` ref。`ci-probe/*` 不触发任何 workflow。

每次推送有十秒超时。被黑洞掉的连接不能阻塞采样器：手动运行的最后一次成功推送发生在 VM 消失
前 47 分钟，而构建还在跑，那是 `git push` 卡住的形状，不是采样器死了的形状。推送失败时样本
在本地继续累积，网络恢复后一次批量送出。每次失败尝试都往 `stages.txt` 追加一行带时间戳的
`[probe] ... push failed`，而不是只打印：step 日志随 VM 一起没了，所以随后的批次里出现的一行
就是“机器还活着、在采样，只是够不到 GitHub”的证明。

把它当断点读，不要当图读。内存平稳时样本停了，说明 VM 被回收，改任何包都没用。内存贴着上限、
`rustc` 或 `ld.lld` 在最上面，说明构建真的是原因。`systemd-oomd` 的 kill 解释了为什么加 swap
没变化：oomd 按 pressure 行动，而换页时 pressure 会上升。`[probe] ... push failed` 行说明
VM 比它的网络活得久，时间戳说明久了多少。

基线是构建输入，不是一个必须每小时跟随 `nixos-unstable` 的分支。没有单独的基线更新器：一次
成功的包更新会把基线一起带前；否则分支停在原地。有一种情况是自动的：rebase 冲突来自上游 bump
同一个包，上游在 merge base 那一侧只动了 `version`/`hash`/`rev`/`tag` 这类行，而分支尖端
携带更新的版本。candidate 取分支的 `package.nix`，像一次更新那样验证，然后才推新基线。其他
情况 —— 上游还改了依赖或构建逻辑、分支不领先、或冲突在别的文件里 —— 留给人。`integration`
重新生成时仍然会拿到今天的基线。包真的更新时，基线移动和包改动一起验证、一起推。

在 CI 还跑 `nix-update` 1.16.0 期间，使用默认 `nix-update-script` 的 release tag 源应该把
tag 写成 `rev = "v${version}"`，而不是 `tag = ...`。`fetchFromGitHub` 会同时记录
`tag = "vX"` 和 `rev = "refs/tags/vX"`；1.16.0 拿 `package.rev or package.tag` 和 feed 的
`vX` 比较，于是这个不匹配把每次空跑变成一次假的 `vX -> vX` 更新，并重算源和依赖的哈希。
`rev = "vX"` 取到同样的归档内容和 fixed-output 路径，但比较相等。上游未发布的 `nix-update`
把这个偏好反了过来（`Mic92/nix-update@4f9f53413ba6`，"fix: prefer tag over rev"；还没有
release 带上它）。CI 的 pin 到达含它的 release 之后删掉这条规则：那时 `tag = ...` 也比较
相等，选哪个只是风格。这个清理只覆盖 fork 自己的分支 —— 同样的拼写在上游 nixpkgs 的几百个包
里就是普通风格，全树扫 `pkgs/by-name` 会是一个没人要的 diff。

重写 commit-ish 字段（`rev`，或 `src` 所指的 `buildCommit`）的自定义 update script，必须在
调用 `nix-update` **之前**做：`nix-update` 从它在 checkout 里求值到的 `<pkg>.src` 重算哈希，
所以事后才写的 commit 会让哈希描述上一个源。字段是完整 commit SHA 时，光靠顺序还不够：
1.16.0 仍会拿那个 SHA 和 feed 的 tag 比较，发现不同，然后把它出现的每一处字面 SHA 都换成
tag 文本 —— `buildCommit` 因此变成 `rust-vX`。把 tag 钉在 `rev` 里，commit 留在它自己的
字段里。

两类失败被当作 runner 环境的问题，而不是 candidate 的问题：runner 磁盘耗尽
（`No space left on device`），以及构建被信号杀死（`exit code 137`、`Killed` 或 `SIGKILL`，
在托管 runner 上通常意味着 VM 撞到内存上限）。这些 leg 只通知并跳过这一轮，不创建
`ci-failed` tag，因为换一个 runner 可能成功。其他任何构建失败都是 candidate 失败。

构建失败时什么都不 commit。leg 推一个 `ci-failed/<branch>/<pkg>/<content-hash>` tag；哈希
覆盖单元的版本，以及它们定义目录相对上游的有效 diff 的并集，不覆盖基线树，也不覆盖另一个包的
改动。单属性的单元仍然精确地摘要 `version=<v>`，所以格式变化没有让已有的 tag 失效；多属性单元
每个属性列一行 `name=version`。之后一个新的 `nixos-unstable` commit，或兄弟包的一次更新，
因此都不会绕过这个 tag，即使它们共享一个数据文件。同一个 candidate 绝不自动重试：删 tag、
改包、换基线，都是人的决定。新版本或包定义的一次编辑会改变哈希，形成新的 candidate。一次成功
的更新只删那个单元的失败 tag，而 tag 查找覆盖单元里的每个属性，所以记在兄弟名下的失败也不会被
重试。

`-f only=pkg/helix` 把一次运行限制在这些分支。`-f verify_only=true` 仍然创建并 rebase
candidate，但跳过 `nix-update`，只跑两项检查：手工修完之后用它做快循环。

### `pkg/` 分支上的测试

`pkg/` 分支上的包用 `doCheck = false` 构建。这些分支存在，是为了给这个 fork 和它的缓存产出
能用的包，不是代替上游的测试矩阵。上游的测试套件常常需要完整的桌面会话、宿主文件系统特性，
或者 Nix 构建 sandbox 有意不提供的工具。

这不是允许掩盖包的构建失败。derivation、IFD 检查、安装内容和可运行程序仍然必须通过。如果一个
包是在为上游 PR 做准备，就在单独的 PR 分支上跑它的测试、满足上游的 review 要求；不要把 fork
的 `doCheck = false` 政策带进那次 review 而不解释。

#### 停下来时怎么被告知

一条无法推进某个包的 leg 会带 `::warning::` 成功结束 step，而 GitHub 对绿色的运行什么都不发
—— 一次埋在每小时日志里的失败曾经九个小时没人发现 —— 所以每条让 leg 停下的路径现在都会在
fork 上开一个 issue，标 `update-failed`：`nix-update` 失败、上一次构建失败且它的 `ci-failed/`
tag 仍然有效、这次构建失败，或者因为分支被移动导致推送被拒。一个分支-包-原因一个 issue，
外加一个分支级的 issue 用于无法自动消解的基线 rebase 冲突；同样的摘要重复出现不新增内容，
版本变化则追加一条评论。candidate 推送成功会关掉这个包的 issue 以及该分支的所有基线 issue。

所以 issue 报告的是熬过了重试的失败，不是第一次掉线的请求。这个区分正是重试的意义：从未变成
issue 的瞬时失败，过后没有东西要关。

### integrate

`integrate` 按 `branches.toml` 的顺序，把每个分支自 merge base 以来的有效 diff 压成当前
`nixos-unstable` 上的一条生成 commit，对分支声明的属性（顶层 `attrs` 加上每个
`[[branch.unit]]` 的 `attrs`，以及 by-name 目录名）跑 `nix-build`，并且只有在它们全部构建成功
之后才推 `integration`。

源分支保留完整历史。`integration` 是生成的、force-push 的产物，所以在那里重放每条更新 commit
对消费者没有价值：`pkg/magpie` 光是 rebase 134 条更新 commit 就要花几分钟。集成的步骤改为
每个分支跑一次 `git merge-tree --write-tree --merge-base`，用 `git commit-tree` 造一条
commit；工作树只在最后检出一次。发布是全有或全无：一个分支的有效 diff 与目前集成出来的树冲突，
整次运行就在推送任何东西之前中止，`integration` 停在原来的 rev。跳过该分支会发布一棵缺了
消费者可能引用的包的树；常见原因是基线还没跟上上游，而 `update` 会在下一次运行解决它，所以
等它比发一套不完整的东西好。fork 的 ref 用 `blob:none` fetch，且 fork 是 promisor remote，
所以 `merge-tree` 和最后的 checkout 只惰性取它们需要的 blob。不带过滤器 fetch 这些 ref 会让
Git 把上游缓存和 fork 的完整树对账，可能花几分钟传输几乎为零的数据。

那些惰性 fetch 是这一步的弱点。GitHub 对未认证的请求回 403（2026-11-25：
`could not fetch ... from promisor remote`，最后 checkout 时退出码 128），所以 fork 的 URL
在 step 局部的 `extraheader` 里带 `PUSH_TOKEN`，传输失败会重试。header 有意只作用于 fork：
这个 PAT 可能读不了 `NixOS/nixpkgs`，而一个不能用的凭据会把本来能用的匿名 fetch 变成 403。
只有 `merge-tree` 退出码 1 才意味着真正的冲突，也只有它才带着分支名中止运行；其他失败同样
中止。两者都不会在没有该分支的情况下发布 `integration`，而 fetch 失败绝不会被误当成冲突。

它没有自己的调度：`update` 每小时跑，所以它的完成就是信号，再挂一个每小时的 cron 只会在几分钟
后重复同样的集成工作和构建分钟。代价是一次被跳过或延迟的 `update` 会把 `integration` 推迟
同样久。

那次构建仍然是漂移检查，但它抓到的差距通常远大于 `update` 和 `integrate` 之间的几分钟。
`nixos-unstable` 按 channel 大小的批次前进，所以这两者通常取到同一个尖端。真正会增长的是分支
的基线：对一个已经是最新版本的包，`update` 什么都不做 —— 不重建，不移动基线 —— 所以一个分支
最后一次验证所用的 unstable 可能是几天前的。`integrate` 把该分支的 diff 应用到当前的 unstable
上，如果包的闭包里有什么在这期间动了，它的 derivation 就变了，得在这里构建；否则这一步是纯
下载。合并出来的树也是没有任何单条 leg 构建过的，所以两个分支各自通过，叠在一起仍可能改变
彼此的 derivation。失败会让运行变红，`integration` 停在原地：分支保留最后一个所有属性都构建
成功的 rev，下一个小时再试。这个顺序就是重点 —— 它让消费者的 pin 指向一个已经在缓存里的 rev，
而不是 `integrate` 还在编译的那个。

合并失败的分支会被跳过并在 warning 里点名；其余的分支仍然发布。

## 新增软件包

1. 从上游 `nixos-unstable` 建一个分支，加 `pkgs/by-name/<shard>/<name>/package.nix`。
2. 声明 `passthru.updateScript`，除非你想手工钉住它。
3. 确保求值不需要 import-from-derivation（见下文）。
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
   （看 leg 的日志）并且进了缓存（见下文）。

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
`doCheck = false` 是 `pkg/` 分支上有意为之的 fork 政策（见 *`pkg/` 分支上的测试*），不是
构建失败的变通方案。

## 为什么不允许 import-from-derivation

nixpkgs 禁止 IFD，`nixpkgs-review` 用 `--no-allow-import-from-derivation` 求值来强制它。
触发它的属性不会大声失败：`nix-eval-jobs` 为那一个属性报错，`nixpkgs-review` 无警告地把它从
列表里丢掉，退出码 0，这个包从未被构建或缓存。症状是一个包静默地永远不出现在缓存里。

Rust 包里常见的原因是：从源 derivation 里读 lockfile：

```nix
# IFD: readFile on a store path that has to be built first
cargoLock.lockFile = "${finalAttrs.src}/Cargo.lock";

# fine: one fixed-output derivation, hashed and substitutable
cargoHash = "sha256-...";
```

`cargoHash` 也是 `nix-update` 能自己 bump 的东西，因为 vendor 哈希住在一个真正的 fixed-output
derivation 里。

## 检查缓存

`update` 或 `integrate` 跑绿本身不意味着某个路径可替代 —— 不同的 nixpkgs 基线会为同一个包
版本产生不同的 derivation。直接问缓存：

```bash
nix-store -q --outputs $(nix-instantiate <pkg>) | while read -r p; do
  curl -sfI "https://mtul.cachix.org/$(basename "$p").narinfo" >/dev/null \
    && echo "$p cached" || echo "$p MISSING"
done
```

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
