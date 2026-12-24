# 与 nixpkgs 社区互动

这个文件规定这个 fork 怎样与 NixOS/nixpkgs 的维护者和 reviewer 互动：提交评论、issue 和 PR，
等待与回应 review，以及评估社区里的 PR。包、commit 和分支内容的上游要求见
[`nixpkgs-contributing.md`](./nixpkgs-contributing.md)。要发送什么、是否拆分、上游提出异议
后怎么办，都由人决定；准备者提出方案并按决定执行。

## 对上游仓库共同遵守

### 写入上游 GitHub 仓库前先由人批准

发往 NixOS/nixpkgs 或其他非本人维护仓库的评论、回复、review、issue 和 PR 正文都先写到
`/tmp/draft-<对象>.md`。人用编辑器阅读和批注，准备者在同一份文件上修改；收到明确的“发”
之后原样发送，不再改字。

这条审批规则不适用于自己 fork 内由 CI 生成的 issue、标签和评论；它们是流水线的内部状态，
按当前任务直接处理。

草稿 PR 也已经对外可见，所以创建和更新草稿 PR 同样算发送。正文可以尚未写完，但每次发往
上游仓库的内容仍需先经人确认，标为 ready 前再确认最终版本。issue 没有草稿状态，本地文件
是唯一的缓冲。

修改已有的 PR 正文或评论时，从 GitHub 当前内容取回文件再改：

```bash
gh pr view <n> --repo NixOS/nixpkgs --json body --jq .body > /tmp/body.md
$EDITOR /tmp/body.md
gh pr edit <n> --repo NixOS/nixpkgs --body-file /tmp/body.md
```

评论用 `gh api repos/NixOS/nixpkgs/issues/comments/<id> --jq .body` 取。不要从旧草稿或记忆
重写：线上内容可能已经变化，凭记忆改会让整节消失、措辞变义或复选框被重置。

### 披露按 fork 的规则

上游 `CONTRIBUTING.md` 的 *Automation/AI policy* 要求所有对外文字披露自动化。这个 fork
有意只保留两处：

- commit 的 `Assisted-by:` trailer；
- PR 正文中的一句披露。

评论、review 和 issue 不写披露句；`Co-authored-by:` 不满足 commit 的要求。上游若对此提出
异议，由人决定怎样回应，不自动把句子加回去。

只用于调研、测试或调试、且输出没有进入贡献内容的 AI 不在范围内。`nix-update`、r-ryantm、
CI 机器人和其他获准运行的机器人免于披露。

### 只写查过的事实

关于上游的版本、tag、PR 作者或文件是否存在，用 `gh` 查；链接里的 sha 和 ref 也必须查过，
不要手工拼。发送前重新核对版本和分支尖端，因为更新机器人可能已经移动分支。

报告观察结果时写清平台、版本和实际会话。没有见过的结果不要写成已验证。

## 先搜索已有工作

无论要开 PR、评论还是 issue，都先查已有的工作：

```bash
gh search prs    --repo NixOS/nixpkgs <name> --state open
gh search prs    --repo NixOS/nixpkgs <name> --state closed --limit 15
gh search issues --repo NixOS/nixpkgs <name> --limit 15
gh pr view <n> --repo NixOS/nixpkgs
```

- 同一个包已有开着的 PR 时，继续在那里协调，不另开一份。
- 已关闭或被拒绝的 PR 也要读；新提案必须回答当时没有解决的原因。
- 移除过的包也搜一下。`pkgs/top-level/aliases.nix` 里的 `throw` 别名通常能指回移除讨论。

## 评论别人的 PR

先读 diff，再判断对方缺了什么。只补充真正的差距，尤其是 fork 能观察到而对方没有环境验证
的信息，例如其他平台、首次运行的副作用、fetcher 或 update script 的问题。一条观察单独写，
并带上发生它的版本和平台。

外部发行版仍在使用旧依赖，不足以要求 nixpkgs 选择旧工具链或旧 API；先说明实际需要兼容的
对象和原因。

还没有确定结论时，写成“观察到的现象 + 可以帮忙测试”。链接 fork 里的工作时使用比较视图
`<base>...<head>`，两边都钉在 sha 上；blob 链接只显示一个文件，也会随分支移动。

不写自动化披露句。

## 开 issue

搜索之后仍没有对应工作，而且需要先让上游决定一件事时，才开 issue；有可提交的代码改动时
直接走 PR。

自己开的 issue 如果决定不再推进，就关闭并在关闭评论中留下已经查到的结论。关闭不是遗忘，
而是让列表只保留仍要处理的事项。

## 开 PR

### 一个 PR 放什么

一次包更新有时会带上几件事。每多一个 PR，就多一轮等待和 reviewer 的注意力，所以“能独立
回退”本身不构成另开 PR 的理由：

- 新版本要能构建或运行所必需的改动，跟着版本更新走。例如新版本新增了一项构建依赖，声明它
  和版本更新属于同一件事。
- 顺手做的改进不自动进入上游：只有它本身值得上游采用时才考虑提交，否则留在 fork。把离线
  依赖、打包结构或闭包大小一起改掉，通常不会增加提交它的理由。
- 如果两项改动都值得 upstream，而且会由同一个 reviewer 基于同一组验证判断，可以放在同一个
  PR 的不同 commit 中，避免多开一轮；只有需要独立决定、独立落地，或合在一起会掩盖主要
  改动时，才拆开。

准备者先说明每项改动放进哪个 PR、为什么会增加或节省一次评审，再按操作者的选择创建分支。

### 选 base 分支

默认使用 `master`。重建规模达到 [`CONTRIBUTING.md`](../CONTRIBUTING.md) 的阈值时改用
`staging`，重建所有 NixOS 测试时使用 `staging-nixos`；不要以 `staging-next` 为目标。

`upstream/nixos-unstable` 是 `upstream/master` 的祖先，可以用
`git merge-base --is-ancestor` 确认。因此把改动从 fork 基线搬到 `upstream/master` 是换基，
不需要重新推导内容。

### 从 `pkg/` 分支复制 PR 分支

`pkg/*` 为 fork 的 CI 提供输入，以 `nixos-unstable` 为基线；上游 PR 使用
`upstream/master` 或 staging 分支。两个用途需要不同的 base，所以不要直接把 `pkg/*` 推成
PR，也不要把它 rebase 到 `upstream/master`。复制一份，只在副本上操作。

```bash
git fetch upstream '+refs/heads/master:refs/remotes/upstream/master'
git fetch upstream nixos-unstable
git show upstream/master:pkgs/by-name/<sh>/<pkg>/package.nix

branch=origin/pkg/<name>   # 本地分支更新时改成本地分支
base=$(git merge-base upstream/nixos-unstable "$branch")
git switch -c pr/<pkg>-<ver> upstream/master
git cherry-pick "$base".."$branch"
```

必须 cherry-pick 范围，不能只取分支尖端；只取尖端会漏掉它之前的 commit。操作完以后，机器人
移动 `pkg/*` 不会改变 PR，PR 上的修改也不会影响 fork 的 CI。

PR 的作者必须是负责这次提交的人。cherry-pick 会把 author 保留为原 commit 的作者，所以机器人
或别人写的 commit 需要改：

```bash
git commit --amend --no-edit --author='Name <email>'
# 多条 commit 时
git rebase upstream/master \
  --exec 'git commit --amend --no-edit --author="Name <email>"'
```

然后确认副本包含完整改动，历史里也没有机器人作者：

```bash
git diff --stat upstream/master...HEAD
git log --format='%h %an <%ae>' upstream/master..HEAD
```

### 推之前验证

- 运行 `nix fmt`。
- 禁止 IFD 求值：`nix-instantiate --eval --strict --option
  allow-import-from-derivation false -A <attr>.drvPath`。
- 构建包，并从结果中运行程序。
- 依赖包和其他平台等 PR 建立后用 `nixpkgs-review-gha` 检查。

构建失败就如实报告并修，不要为了让检查变绿而关闭检查。需要 IFD 的包会被
`nixpkgs-review` 丢弃，无法进入正常验证。

### Commit 消息

上游要求的 subject 和 body 见
[`nixpkgs-contributing.md`](./nixpkgs-contributing.md)。重大或破坏性包改动还要在
`doc/release-notes` 中写一条。

这个 fork 还要求保留实际运行的披露：

```text
Assisted-by: <tool> <version> (model <name>)
```

这里必须填写实际产出这次改动的工具、主模型和版本；获准运行的机器人不需要。

### 创建 draft PR

```bash
git push origin HEAD:refs/heads/pr/<pkg>-<ver>
gh pr create --repo NixOS/nixpkgs \
  --base <目标分支> \
  --head mtul0729:pr/<pkg>-<ver> \
  --draft
```

commit trailer 不覆盖 PR 正文。正文要单独写明：

```text
Prepared with <tool> <version> (model <name>); reviewed before submission.
```

正文使用上游模板，不自行改格式：

```bash
gh api repos/NixOS/nixpkgs/contents/.github/PULL_REQUEST_TEMPLATE.md \
  --jq .content | base64 -d
```

保留模板的结构和链接定义，只勾实际发生的事。即使什么都不勾，也不要删除模板中的复选框；
未勾选本身也是给 reviewer 的信息。模板里的 *Follows the automation/AI policy* 要求正文
有上面的披露句，勾选才成立。

关联相关 issue。人确认正文和验证结果之前，保持 draft。

### 用 fork 的 nixpkgs-review-gha 复查

PR 在标为 ready 前要运行一次复查，此后每次推送都要重跑。runner 是
[`Defelo/nixpkgs-review-gha`](https://github.com/Defelo/nixpkgs-review-gha) 在
`mtul0729/nixpkgs-review-gha` 上的 fork：

```bash
gh workflow run review.yml -R mtul0729/nixpkgs-review-gha -f pr=<n>
```

它接受 PR 号，所以要在 PR 创建后运行。默认检查 `x86_64-linux` 和 `aarch64-linux`，允许
unfree，结果由 `@nixpkgs-review-gha` 回帖。`meta.platforms` 没声明的平台用
`-f <platform>=no` 关闭，不为这些平台争论失败。

判断结果看 PR 上的 `nixpkgs-review` 评论，不看 workflow 状态。包构建失败时 workflow 仍然
可以是绿色，因为绿色只表示 workflow 已跑完。失败时先确认错误来自目标包还是依赖；没有显示
目标包构建成功的评论，PR 就不能标为 ready。

### 等待 review

没人 review 是常态。`9.needs: reviewer` 和 `7.no default reviewers` 只表示没有自动指派。

先让 PR 容易浏览：标题写清改了什么、为什么，正文给出验证结果，标签和复选框填准确。也可以
请非 committer 先 review；committer 经常筛选已经有 review 的 PR。确有需要时礼貌地 @ 一位
相关的人，不要无理由反复点名。

至少一周没有活动后，按上游
[How can I get a committer to look at my PR?](../CONTRIBUTING.md#how-can-i-get-a-committer-to-look-at-my-pr)
选择渠道；不必一直等，也不要只把同一句催促换一个地方重发。上述办法都无效时，再按
[Nothing helped](../CONTRIBUTING.md#nothing-helped) 决定是否升级。具体主题和房间以这些章节为准。

PR 卡住不影响 fork。保持正文和验证结果最新；只在 GitHub 报告冲突时 rebase，不为了排到
更前面而 rebase。`pkg/*` 分支才是 fork 的产品，上游 PR 是可选出口。

收到 review 后按意见性质处理：修改行为的要求照做并回答；名称、风格这类小改动直接完成；
如果演变成设计争论，说明一次立场，然后接受 review 的形态或关闭 PR。

### 合并之后

- 删除本地和远端的 `pr/<pkg>-<ver>` 分支。
- 只有人要求把改动带进某个 release 时才 backport。
- 不改 `branches.toml`；是否移除其中与这次 PR 有关的项由人决定。
- 构建和 review 通过不证明缓存已可替代；按 [`ci.md`](ci.md) 检查对应 store path 的缓存。

## 评估别人的 PR

评估的目的是决定是否采用对方改动，不是替对方发 release。构建 PR 的 head，并在一次性的
`test/<pkg>-<pr>` 分支上试验，保持 `pkg/*` 干净。

PR head 往往基于较新的上游分支，不能直接替换当前打包版本。取 patch 时用 `fetchpatch2`
钉住 commit；直接使用 head 作为 `src` 时，使用 `<version>-unstable-<date>` 版本号。不要用
PR 的 `.diff` URL，作者 force-push 后内容会变。

构建交给 `build-branch.yml`，步骤见 [`ci.md`](ci.md) 的“运行和排查”。评估分支不写进
`branches.toml`。

读 diff 只能确认代码想做什么，不能证明效果。按 PR 声称的结果做一次可观察验证：

- 截图能证明外观，交互还要实际点击并确认事件落在目标窗口。
- 模拟点击前先确认窗口位于哪个 output，并按窗口截图的缩放换算坐标；用错缩放时，工具可能
  报告成功，事件却落在另一台显示器。
- 需要客户端主动请求的协议能力，要先确认应用确实请求了它；否则得到的是“没有启用”，不是
  “实现不工作”。
- 结论写清测试环境、版本和实际看到的结果。

决定之后删除试验分支、worktree 和构建产物。需要留给以后维护者的结论写进对应 `pkg/*` 分支的
包 README 或代码注释；上游已经解决或拒绝的决定留在上游 issue 或 PR。
