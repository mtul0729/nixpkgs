# 分支与 Git

`pkg/*` 怎样从上游基线长出、重建和推送，以及长期跟踪上游 PR 时怎样维护两层提交。分支模型见
[README.md](README.md)，流水线如何验证这些分支见 [ci.md](ci.md)，本机仓库约束见
[local.md](local.md)。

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
确认没有带回旧基线，也没有漏掉 patch、删除的别名或其它辅助文件。然后用下面 *推送与重建* 的
lease 形式替换旧分支尖端。

## 让 `pkg/` 分支跟随上游 PR

这里的 `pr/*` 是准备提交给上游的 fork 改动，不是包的 `src`。如果包本身直接跟踪一个活跃的
上游 PR，按 [`usage.md`](usage.md) 的 *源、PR 分支与补丁* 选择源；`pkg/*` 仍从
`nixos-unstable` 长出，不因此改变 base。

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

## 推送与重建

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
