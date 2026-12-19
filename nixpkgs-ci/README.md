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
   之后重建是缓存未命中，而不是错误。它也是为什么 fork 私有的依赖构建选项会造出没有别人缓存
   的 derivation：不要为了缩小闭包覆盖默认配置；默认能构建就用默认，只有它确实不行时才覆盖，
   并写明不覆盖会坏在哪。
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

分支清单只有一份，在 `branches.toml`（字段见下）。需要随实现长期保留的包内约束写在对应
`pkg/*` 分支的包文件旁，不放在 `master` 的按包笔记里。
`master` 和 `integration` 的写法见上面的 *模型*。

分支不必追上游尖端：`update` 每轮把它 rebase 到当次运行取到的 `nixos-unstable`，所以落后
不等于要 merge。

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
  `all-packages.nix` 或插件集里的同源属性需要点名；嵌套属性写成
  `zellijPlugins.room`。
- `update = false` 关掉 `nix-update`，但仍会 rebase、求值、参与 `integration`。
- 更新单元、间隔和属性不能重复的规则见 [`ci.md`](ci.md) 的 *更新频率*。

`pkg/helix` 是有意做成增量的。nixpkgs 的 `steelix` 复用 `helix.defaultGrammarsOverlay`，
它本身也基于 `helix-unwrapped` 构建。在这个 fork 里改这两个包中的任何一个，都会改变 `steelix`
的 derivation，丢掉它的二进制缓存命中。所以分支把 `helix-master` 作为自己的属性携带，不遮蔽
上游的包。

上游 `master` 不参与这条流水线：分支从 `nixos-unstable` 切出，每个 job 都基于它。看上游
`master` 唯一剩下的理由，是准备给 nixpkgs 的 pull request 时，确认某项改动是否已经落地。

## 文档

设计之外的细节按主题分在几篇里，改哪一块先看哪篇：

- [`../AGENTS.md`](../AGENTS.md) —— agent 的常驻契约和任务入口
- [`ci.md`](ci.md) —— workflow、更新和接入规则、运行排查、测试、失败通知、缓存
- [`usage.md`](usage.md) —— 改控制面、新增和修复包的操作顺序
- [`branches.md`](branches.md) —— 分支重建、长时间跟踪上游 PR、推送和 rebase
- [`local.md`](local.md) —— 本机仓库、remote、worktree、review 路径、sandbox 和缓存边界
- [`community.md`](community.md) —— 与 nixpkgs 社区互动：评论、issue、PR、review 和评估别人的 PR
- [`nixpkgs-contributing.md`](nixpkgs-contributing.md) —— 上游贡献规则的摘要，带指回原文的指针
