# AGENTS.md

这个 fork 的 agent 契约和任务入口。设计在
[`nixpkgs-ci/README.md`](nixpkgs-ci/README.md)；这里只说常驻规则和该从哪份文档继续读。
软件包本身仍按上游 nixpkgs 的政策写，fork 与上游冲突时以 fork 为准。

## 这个 fork 怎么运行

- `nixos-unstable` 是流水线的基线。缓存以 derivation 为键，所以基线、依赖或版本一变，原来的
  缓存条目就不再适用。
- `pkg/<name>` 是“这一份源在基线上验证过”的声明。一条分支拥有一份源；由它派生的属性都在
  同一条分支上，更新也按实际被一起改写的 derivation 分组。
- `integration` 是给消费者的发布树：`nixos-unstable` 加上每个 topic 分支的有效 diff。只有
  合并后携带的每个属性都构建成功，它才前进。
- `master` 是控制面，只放 CI 和文档。它跟随 `nixos-unstable`，但自己不参与求值；软件包代码
  放在 topic 分支，不放在 `master`。

## 不变量

- **分支边界是源。** 不同源的包不塞进一条分支，同源的属性也不拆开：源一动，它们必须一起
  验证。分支从 `nixos-unstable` 长出，不从 `master` 长出；换了基线就是另一组 derivation。
- **包的来源看已有包，不看新增产物。** 提出新 `pkg/<name>` 前，先在 `branches.toml` 和
  已有包定义里找承载该上游项目的包。同一个项目新增的可执行文件、插件、workspace 成员或
  打包入口，都复用那条分支和包定义；由它派生的子 derivation 不等于新的 `pkg/*`。只有没有
  任何现有包承载这个上游项目，且它自己是独立打包单元时，才新建分支。
- **主 checkout 只承载控制面。** 承载 `master` 的主 checkout 始终留在 `master`；不要用
  `git switch` 或 `git checkout` 把它切到 `pkg/*`、`fix/*`、`pr/*` 等包分支。包改动只在
  独立 worktree 中检出和提交，主 checkout 只用来查看控制文档、CI 配置和做 `master` 上的
  改动。
- **发布前已经构建。** `update` 在 candidate 的每个属性都构建成功后，才把 candidate 推到
  `pkg/*`；`integrate` 在合并后的整棵树都构建成功后，才推 `integration`。手工推
  `integration` 会绕过这道闸门，也会在下次生成时覆盖掉，所以发布只通过 `integrate`。
- **失败由人决定下一步。** `ci-failed` 记着一个实际失败过的 candidate。移动上游基线或更新
  兄弟包不会改变这个 candidate 的身份；改包、换基线或删除那个 tag 都是人的选择，因此它不会
  被自动重试。机制见 [`nixpkgs-ci/ci.md`](nixpkgs-ci/ci.md)。
- **`master` 的历史解释控制面的变化。** CI 会把它 rebase 到上游尖端，新 commit 追加在已有
  历史后面；本地压平或 amend 已发布的 commit 会丢掉决定的原因，也会和 CI 的 force-push
  相撞。
- **共享缓存来自共享 derivation。** 依赖的构建选项也是 derivation 的一部分。为了缩小闭包只给
  一个包改选项，会造出一个没有其他包复用的变体；它不会命中共享缓存，依赖或基线一变就还要
  重新构建，缓存覆盖不到的平台只能由用户自己编译。省下的体积抵不过这份成本。默认配置能构建
  就用默认；只有默认选项确实不适合这个包时才覆盖，并在代码旁说明原因。

## 交给人 review

需要人读改动时，交付的是可打开的普通文件，不是分支名或分页器里的文本。改动只在提交或分支里
时，先在 worktree 里检出；已有工作区就直接用。回复开头说明 worktree 的绝对路径，并一次列出
全部待读文件的绝对路径，用户用自己的编辑器打开。不要把 `git show <rev>:<path>` 或 `less`
当作完整文件的阅读入口；`git show` 只用于查某一次改动。具体做法见
[`nixpkgs-ci/local.md`](nixpkgs-ci/local.md) 的 *交给人 review*。

## 从任务找到文档

- **改 `master`、文档或 CI：** 先读 [`nixpkgs-ci/README.md`](nixpkgs-ci/README.md) 和
  [`nixpkgs-ci/usage.md`](nixpkgs-ci/usage.md)。开始前把本地 `master` rebase 到
  `origin/master`。
- **新增或修改软件包：** 读 `pkgs/README.md`、`pkgs/by-name/README.md`、
  [`nixpkgs-ci/nixpkgs-contributing.md`](nixpkgs-ci/nixpkgs-contributing.md) 和
  [`nixpkgs-ci/usage.md`](nixpkgs-ci/usage.md)；在独立 worktree 里从
  `upstream/nixos-unstable` 工作。
- **设计或修改流水线：** 先读 [`nixpkgs-ci/README.md`](nixpkgs-ci/README.md)，确定改动服务
  哪一条不变量，再读 [`nixpkgs-ci/ci.md`](nixpkgs-ci/ci.md)。文档已经给出机制时照文档做；
  要判断某个工具确实做不到某件事，读当前安装版本的 `--help` 或源码，并先和
  `pkgs/by-name/` 里的同类用法对照，再决定是否需要变通。
- **与上游打交道：** 开 PR、评论、review 或 issue 之前，读
  [`nixpkgs-ci/community.md`](nixpkgs-ci/community.md) 和
  [`nixpkgs-ci/nixpkgs-contributing.md`](nixpkgs-ci/nixpkgs-contributing.md)。上游 PR 有自己的
  base 和用途；`pkg/*` 是流水线的输入，不是 PR 分支。
- **推送、重建分支或跟踪上游 PR：** 读 [`nixpkgs-ci/branches.md`](nixpkgs-ci/branches.md)。
- **本地环境与缓存：** 读 [`nixpkgs-ci/local.md`](nixpkgs-ci/local.md) 和
  [`nixpkgs-ci/ci.md`](nixpkgs-ci/ci.md)。常规构建由 CI 完成并填缓存；本地负责求值、检查定义
  和确认缓存是否已有对应 store path。
