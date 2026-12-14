# 上游：PR、评论与 issue

范围：这个 fork 怎么把东西发给 NixOS/nixpkgs —— pull request、在别人的 PR 下的评论与 review，
以及 issue。

nixpkgs 对一个软件包、一条 commit 或一个分支有什么要求，不在这里；那些汇总在
[`nixpkgs-contributing.md`](./nixpkgs-contributing.md)，并指向真正有权威的上游文件。哪个包走这条
路、一项改动怎么拆，是人给出的输入；这里决定的是流程。

## 基本规则

- **披露听这个 fork 的，不照搬上游。** 上游 `CONTRIBUTING.md` 的 *Automation/AI policy* 要求
  commit、PR 正文、评论、review、issue 一律披露。本 fork 只保留两处：commit 的 `Assisted-by:`
  trailer，以及 PR 正文里的一句话。前者是上游合并时真正会检查的东西；后者是模板里
  *Follows the automation/AI policy* 那个勾选的依据。**评论、review、issue 不写披露句** ——
  它们是讨论，不是提交物，而这个 fork 的规则优先于上游的规则。这是有意偏离，不是漏写；上游若
  因此提出异议，由人决定怎么回应，不要自动把句子加回去。`Co-authored-by:` 不满足 commit 的
  披露要求。
- **对外文字先落本地文件，人读过并说“发”才发送。** 评论、回复、review、issue 和 PR 正文都先
  写到 `/tmp/draft-<对象>.md`；人用编辑器读、批注，准备者在同一份文件上迭代，收到明确的“发”
  之后原样发送，发送前不再改字。PR 可以先建 draft 当缓冲 —— 被看见但还没写完无妨，标 ready
  之前仍要人点头；issue 没有 draft，文件就是唯一的缓冲。草稿 PR、一条评论，都算“发出去”，
  所以都走这个流程。
- **提之前先查规范，再对照语料。** 一个包做了别的包都不做的事，review 里一定会被问到，而那个
  “怪”的地方通常是误诊。读 `doc/hooks/` 和 `doc/languages-frameworks/`，再 grep `pkgs/by-name`
  里的同类包。开 PR 之前做，比 reviewer 问了之后再做便宜 —— 而且这本来就是写这个包时该做的检查。
- **先验证再断言。** 关于上游的事实（tag、版本、谁开的 PR、某文件是否存在）来自 `gh`，不是记忆。
  链接里的 sha 或 ref 必须是查过的，绝不手工拼 —— 猜出来的 sha 只会 404。
- **改 PR 正文或评论，从线上那一份改，绝不从草稿或记忆改。** 先取下来，改文件，再送回去：

  ```bash
  gh pr view <n> --repo NixOS/nixpkgs --json body --jq .body > /tmp/body.md
  $EDITOR /tmp/body.md
  gh pr edit <n> --repo NixOS/nixpkgs --body-file /tmp/body.md
  ```

  本地草稿在任何一侧变动的那一刻就开始分叉；凭记忆重写的正文会以 diff 里看不出来的方式漂移 ——
  整节消失、措辞改变含义、复选框被重置。GitHub 上的那一份是唯一的事实来源；评论同理，用
  `gh api repos/NixOS/nixpkgs/issues/comments/<id> --jq .body` 取。
- **写实际观察到的东西** —— 版本、平台、会话。说清在哪里、在哪个版本上看到的，读者才知道它
  为什么重要、什么时候可能已经不再成立。发送前一刻再核一遍数字：更新机器人会移动分支，一小时前
  抄下的版本可能已经过期。
- **豁免：** `nix-update`、r-ryantm、CI 机器人，以及其他维护者认可的机器人。只为调研、测试或
  调试使用 AI，只要它的输出没有进入贡献内容，就不在范围内。

## 1. 先搜索

无论形式是 PR、评论还是 issue，先找已有的工作再往上加。重复的东西白白花掉 reviewer 的时间：

```bash
gh search prs    --repo NixOS/nixpkgs <name> --state open
gh search prs    --repo NixOS/nixpkgs <name> --state closed --limit 15
gh search issues --repo NixOS/nixpkgs <name> --limit 15
gh pr view <n> --repo NixOS/nixpkgs        # files, review state, when it last moved
```

- 同一个包有**开着的** PR：不要开一个竞争的。走 §2。
- **已关闭或已被拒绝**的值得读：它通常写明了原因，新的贡献必须回答那个原因。
- 连**移除**也搜一下。上游移除一个包后会在 `pkgs/top-level/aliases.nix` 留一个 `throw` 别名，
  而移除它的那个 PR 通常保存着讨论。

## 2. 在别人的 PR 下评论

协调是搜索的正常结果，不是安慰奖。带上这些：

- fork 测到了他们不可能测到的东西：他们不测的平台上的失败、首次运行的副作用、fetcher 或
  update script 的坑。一段一条，每条写明是在什么上面观察到的。
- 说缺什么之前先读他们的 diff。如果他们已经在做那件事，就说出来 —— “这个值得保留，原因是……”
  —— 只提真正发现的那点差距。把已有的东西写成缺失，在作者眼里就是噪音。
- 表述成“观察 + 可以帮你测”，除非结论已经确定 —— 那就直说。不要用一条在 nixpkgs 里不适用的
  理由去给建议留后路：那里的依赖从来不是约束，所以“旧发行版”不是选旧工具链或旧 API 的理由。
- 链接 fork 里的工作时用 **compare view**（`<base>...<head>`，两个 sha），不要用 blob：前者展示
  整个改动，钉在 sha 上还能在更新机器人移动分支之后保持不动。
- 结尾不写披露句（见 *基本规则*）；写清你测了什么、在哪个版本和平台上测的就够了。

## 3. Issue

- 开之前先搜（§1）。还没有东西可提、但需要先确认一件事时 —— 比如上游到底要不要这个东西 ——
  issue 才是对的形式。
- **我们开的 issue，一旦决定不再推进就关掉**，并把学到的东西留在关闭评论里。我们不打算推动的
  事不该占着上游的列表；记录对以后接手的人仍然有价值。这是默认做法，不是特例。

## 4. 开 PR

`pkg/*` 分支承载的是软件包。它们喂 CI 和 sysadmin，不是 PR 的载体。两个用途要不同的 base ——
CI 要 `nixos-unstable`，PR 要 `upstream/master` —— 所以一个分支不可能同时服务两者。
**绝不要把 `pkg/*` 本身推成 PR 分支，也绝不要把它 rebase 到 `upstream/master` 上。** 复制一份，
推那份。

### 一个 PR 装什么

- 一个 PR 一个逻辑单元，一个逻辑单元一条 commit。
- 拆分的经验法则：*让新版本能构建或运行所必需*的改动跟着版本 bump 走；能独立成立的改动 ——
  离线资源、vendored 数据、缩小闭包、重新组织打包方式 —— 是单独的 PR。
- 拆不拆是人决定的。准备改动的人列出单元，人来选。
- 人说要一起发时，承载多个单元的分支仍然作为一个 PR 发出；那时 commit body 必须逐条交代。

### 选 base 分支

- 按 [`nixpkgs-contributing.md`](./nixpkgs-contributing.md) 里的 base 分支规则走 —— `master`，
  除非重建数量把它推到 `staging`。
- 绝不要以 `staging-next` 为目标。
- 这里 `nixos-unstable` 和 `master` 不是对手：`upstream/nixos-unstable` 是 `upstream/master`
  的祖先（`git merge-base --is-ancestor` 可以证明），所以把 fork 的改动 rebase 到 master 上是
  换基，不是重写。

### 复制出 PR 分支

```bash
git fetch upstream '+refs/heads/master:refs/remotes/upstream/master'
git show upstream/master:pkgs/by-name/<sh>/<pkg>/package.nix   # has upstream already got it?
```

```bash
branch=origin/pkg/<name>   # use the local pkg/<name> instead if it is ahead
base=$(git merge-base upstream/nixos-unstable "$branch")
git switch -c pr/<pkg>-<ver> upstream/master
git cherry-pick "$base".."$branch"
```

cherry-pick 的是**范围**，不是分支尖端：只 cherry-pick `pkg/<name>` 会丢掉更早的 commit。
这些 commit 按原顺序落到 `upstream/master` 上，历史因此完整保留。直接写分支名，不要依赖模式
匹配。

作者必须是为这个 PR 负责的人。cherry-pick 保留原作者，所以当 commit 是机器人或别人写的，
要改过来：

- `git commit --amend --no-edit --author='Name <email>'` 改尖端，不碰内容和消息。
- 有多条 commit 时，跑
  `git rebase upstream/master --exec 'git commit --amend --no-edit --author="Name <email>"'`。
  保留原时间戳，除非有理由移动。
- fork 上的 commit 本来就是提交者本人写的，就跳过这一步。

副本与原分支解耦：之后机器人往 `pkg/*` 推不会移动 PR，PR 上的工作也不会打扰 CI 消费的东西。
完事后确认：

```bash
git diff --stat upstream/master...HEAD    # complete change
git log --format='%h %an <%ae>' upstream/master..HEAD
                                          # complete history, and a human author
```

### 推之前验证

- 格式：`nix fmt` —— CI 强制执行 nixfmt。
- 不带 IFD 求值：`nix-instantiate --eval --strict --option allow-import-from-derivation
  false -A <attr>.drvPath`。需要 IFD 的包会被 `nixpkgs-review` 静默丢弃，永远进不了缓存。
- 构建，并从 `./result/bin` 运行程序，开启 sandbox。
- 依赖包和其他平台等 PR 存在之后覆盖 —— 见
  [*用 nixpkgs-review-gha 复查*](#用-nixpkgs-review-gha-复查)。本地工作止于这个包本身。
- 有东西构建不了，就别动分支，如实报告。绝不要为了让 CI 变绿而关掉检查。

### Commit 消息

- subject 形式、结尾不加句号、body 写原因，都是 nixpkgs 的规则 —— 见
  [`nixpkgs-contributing.md`](./nixpkgs-contributing.md)。
- 重大的或破坏性的包改动要在 `doc/release-notes` 里写一条。
- 然后是本 fork 特有的部分：除非改动来自豁免的机器人，commit 必须带一个 trailer，写明工具与
  主模型的名字和版本：

```
Assisted-by: <tool> <version> (model <name>)
```

按真正产出这次改动的运行来填 —— 政策要的是主模型的名字和版本，不是一个泛称，所以它必须对应
实际干活的那次运行。

### 提交

```bash
git push origin HEAD:refs/heads/pr/<pkg>-<ver>
gh pr create --repo NixOS/nixpkgs --base <master|staging> --head mtul0729:pr/<pkg>-<ver> --draft
```

PR 正文要单独披露自动化 —— commit trailer 不覆盖它。一句话就够：

```
Prepared with <tool> <version> (model <name>); reviewed before submission.
```

正文**照上游的 PR 模板**写，不要自创格式：

```bash
gh api repos/NixOS/nixpkgs/contents/.github/PULL_REQUEST_TEMPLATE.md --jq .content | base64 -d
```

保留它的结构和链接定义，把摘要放在注释要求的位置，只勾真正发生的事 —— 模板要求即使什么都没勾
也不要删掉它，未勾的框对 reviewer 是信息，不是失败。模板自带一个
*Follows the automation/AI policy* 复选框：勾它就是一句断言，所以上面那句披露必须在正文里，
这个勾才成立。

关联相关 issue，在人审过之前保持 draft。

### 用 nixpkgs-review-gha 复查

每个 PR 在标为 ready 之前都由 fork 的 runner 复查一遍，之后每次推送再复查。OfBorg 也会构建
同样的改动，但它的队列不归我们调度，报告也是写给 reviewer 的；这个 run 是我们自己能启动、
能在请别人看之前先读的。runner 是
[`Defelo/nixpkgs-review-gha`](https://github.com/Defelo/nixpkgs-review-gha) 在
`mtul0729/nixpkgs-review-gha` 的 fork；它的 `review` workflow 是入口。

```bash
gh workflow run review.yml -R mtul0729/nixpkgs-review-gha -f pr=<n>
```

- 它接受 PR 号，所以在 `gh pr create` 之后跑，不是推送之前。对同一个 PR 重跑，复查的是当时的
  head。
- 默认值就是包 PR 通常想要的：`x86_64-linux` 和 `aarch64-linux`、`allow-unfree`，结果是
  `@nixpkgs-review-gha` 回帖。`meta.platforms` 没声明的系统关掉
  （`-f x86_64-darwin=no -f aarch64-darwin=no`），不要去争论那里的失败。
- **读它回的评论，不是 run 的状态。** 包构建失败时 workflow 照样变绿：结果在 PR 上的
  `nixpkgs-review` 评论里，绿色对勾只说明 workflow 跑完了。失败的也可能是依赖 —— 先看错误
  点的是哪个 derivation，再怪这个包。
- 失败按本地失败处理：修、重跑、绝不为了变绿关检查。评论没说这个包构建成功的 PR 就不算 ready，
  其他检查说什么都一样。

### 等待期间

一个没人 review 的 PR 是常态，不是失败。`9.needs: reviewer` 加上 `7.no default reviewers`
只说明没有被自动指派。

CONTRIBUTING.md（*I opened a PR, how do I get it merged?*）列了上游提供的推广渠道。这个 fork
不用它们：几周、几个月都正常，催 review 消耗的社区善意比 PR 本身的价值还高。不要 bump PR、
不要在“PRs ready for review”帖子里发言、不要在 review-requests Matrix 房间问、不要 @ 维护者、
也不要用“PRs in distress”帖子。

反过来，让 PR 保持容易合并，然后放着：

- 只在 GitHub 报冲突时 rebase，不要为了往队列前面挪而 rebase。
- 让正文和验证部分保持最新，晚到的 reviewer 不用先问问题就能动手。
- PR 卡住不影响 fork。`pkg/*` 分支才是产品；PR 是可选的出口，合并之后能省掉 fork 的维护。
  下游没有任何东西等它。

review 真的来了，按它改什么来判断：改行为的，照做并回答问题；小而表面的（一个名字、上游偏好的
风格），直接做；变成设计争论的，把立场说一次，然后要么接受 reviewer 的形态，要么关掉 PR。

### 合并之后

- `git branch -D pr/<pkg>-<ver>`，GitHub 留下远端分支的话一并删掉。
- 人想要这个改动进某个 release 时才 backport。
- `branches.toml`：别动。事后删掉 `[[branch]]` 表是人的决定。
- 绿色的 run 不证明可替代 —— 去 `mtul.cachix.org` 对比 store path 的 `.narinfo`。

## 5. 评估别人的 PR

当问题是要不要采用别人提的改动，而不是要不要发一个：

- **构建 PR，不是构建 release。** head 通常远在最后一个 tag 之后的上游分支上，它的 diff 可能
  根本不适用于我们打包的版本。要么用钉在某个 commit 上的 `fetchpatch2` 取 patch —— PR 级别的
  `.diff` URL 在作者 force-push 时会变 —— 要么把 `src` 指向 head commit，给包一个
  `<version>-unstable-<date>` 的版本号。在一次性分支 `test/<pkg>-<pr>` 上做；包分支保持干净，
  评估的任何产物都不进 `pkg/*`。
- **CI 是唯一的构建者。** 用 `build-branch.yml` 构建，它把分支当参数：

  ```bash
  gh workflow run build-branch.yml -R mtul0729/nixpkgs -f branch=test/<pkg>-<pr>
  ```

  它构建分支相对其 merge base 改动的 by-name 包，或 `-f attrs=...` 指定的那些，结果推到
  `mtul.cachix.org`。`branches.toml` 是给 CI 维护的分支用的；评估分支不属于那里，哪怕只放
  一小时。本地用 `--max-jobs 0` 替换成 CI 构建的东西；见
  [`usage.md`](usage.md) 的 *本地使用这个 fork*。
- **测 PR 声称的效果。** 它说两根 bar 会变成一根，证据就是只有一根 bar 的截图。读 diff 只能
  知道代码想做什么，不知道窗口长什么样 —— 两者之间的差距正是评估的意义。
- **检查客户端需要主动请求什么。** compositor 授予一种装饰模式；无边框窗口、自定义标题栏、
  拖动/缩放处理，都是应用必须先请求、再自己实现的东西。应用从不请求，compositor 这边怎么设置
  都不会让改动出现 —— 这就是“这个 PR 在这里不工作”和“这个 PR 在这里根本没得到机会”的区别。
  写给作者之前先分清是哪一种。
- **截图只显示外观；交互需要一次真正落点的点击。** 指针注入是有效的，但坐标必须指向窗口所在的
  output：默认打到一个 output 的点击工具会报成功，而每次点击都落在另一台显示器上，这种静默的
  落空看起来和输入通路彻底坏掉一模一样。先确定窗口的 output，再按窗口截图自己的缩放而不是
  output 的缩放换算，然后才下结论说输入不通。没有实际试过交互，就说明没试过。
- **决定之后清理。** 分支、`branches.toml` 表、worktree、构建产物。只有未来的读者否则得重做
  这次评估时，才保留 `notes/<pkg>-<pr>.md`。

## 6. 让 `pkg/` 与它的 PR 保持同步

一个既从 fork 出货、又向上游提了 PR 的包，对两类读者各有一个事实来源。用历史把它们关联起来，
不要靠手工：

- **upstream-bound commits** —— PR 携带的内容，作为分支上最前面的几条 commit；
- **fork-only commits** —— nixpkgs 不会接受的东西，叠在它们之上。

`pr/<pkg>-<ver>` 是第一组的副本（见 [*复制出 PR 分支*](#复制出-pr-分支)）；第二组正是两个分支
不同的原因。分支需要持续跟随一个开着的 PR 时才按这个形状来 —— 一次性提取不用，那用一条 commit
更简单；fork 与 PR 内容相同也不用，那时它退化成那一条 commit。

每次 review 修改和版本 bump 都会回本。同步就是对 fork-only commits 做一次 rebase，
upstream-bound 的内容因此既不用手工重新推导，也不会被改两遍：

```bash
git fetch upstream
git switch -c tmp/<pkg>-pr upstream/nixos-unstable
git cherry-pick <the PR's commits>                      # PR content against CI's base
git rebase --onto tmp/<pkg>-pr <old upstream-bound tip> pkg/<pkg>
```

cherry-pick 范围而不是 PR 尖端，理由同 [*复制出 PR 分支*](#复制出-pr-分支)。这一步存在，是因为
`pr/*` 是从 `upstream/master` 切的，而它的尖端不是 `nixos-unstable` 的祖先：拿它当 base 会把
master 领先的一切拖进分支 diff —— 写这段话时有 1382 个 `package.nix` —— CI 随后就会认为这些
文件属于这个分支。所以 upstream-bound commit 是*PR 在当前 `nixos-unstable` 上的 diff*，
不是 PR 的 commit 对象。

release note 是这一步常见的冲突点：PR 把它的那一行加进当时的周期文件（按 `upstream/master` 的
样子），而在 `nixos-unstable` 上同一个文件往往还是 PR 写作时的骨架。保留分支里的版本，把那一行
放回它该在的标题下；PR 里其他东西都不该需要手工处理。

rebase 出现冲突，意味着上游改了这个目录也改的一行；在 fork-only commit 里解决它。不要手工重新
推导 fork 的内容，也不要改 PR 副本去迎合：该去上游的东西以它自己的 PR 形式过去，而且那是人的
决定。

PR 合并后，upstream-bound commits 会自己掉出去 —— `git rebase` 会跳过 patch 已经在上游的
commit：

```bash
git fetch upstream
git switch pkg/<pkg>
git rebase upstream/nixos-unstable
git log --oneline upstream/nixos-unstable..pkg/<pkg>    # only the fork-only commits
```

合并进来的版本与携带的不同时，commit 不会掉出去：取上游的版本、删掉我们的，不要逐行往它的
方向解决。

推之前检查：

```bash
git log --oneline upstream/nixos-unstable..pkg/<pkg>    # the expected commits, nothing else
git diff <pr tip>...pkg/<pkg>                           # exactly the fork-only delta
base=$(git merge-base upstream/nixos-unstable pkg/<pkg>)
git diff --name-only --diff-filter=AM "$base" pkg/<pkg> -- 'pkgs/by-name/*/*/package.nix'
```

包的 `README.md` 用文字记录这个划分 —— 哪些是 upstream-bound、哪些留下、以及分支只剩 delta 后
把它删掉；`pkgs/by-name/si/siyuan/README.md` 和 `pkgs/by-name/ma/magpie/README.md` 是两个例子。
重塑一个已有分支不需要清 `ci-failed`：`integrate` 会把分支压成一条，而 tag 的内容哈希覆盖的是
包的有效 diff，不是 commit 布局。
